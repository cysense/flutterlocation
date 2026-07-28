package com.lyokone.location;

import android.Manifest;
import android.annotation.TargetApi;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.IntentSender;
import android.content.pm.PackageManager;
import android.location.Location;
import android.location.LocationManager;
import android.location.OnNmeaMessageListener;
import android.os.Build;
import android.os.Bundle;
import android.os.Looper;
import android.util.SparseArray;

import androidx.annotation.Nullable;
import androidx.annotation.VisibleForTesting;
import androidx.core.app.ActivityCompat;

import com.google.android.gms.common.api.ApiException;
import com.google.android.gms.common.api.ResolvableApiException;
import com.google.android.gms.location.FusedLocationProviderClient;
import com.google.android.gms.location.LocationCallback;
import com.google.android.gms.location.LocationRequest;
import com.google.android.gms.location.LocationResult;
import com.google.android.gms.location.LocationServices;
import com.google.android.gms.location.LocationSettingsRequest;
import com.google.android.gms.location.LocationSettingsStatusCodes;
import com.google.android.gms.location.SettingsClient;
import com.google.android.gms.location.Priority;

import io.flutter.plugin.common.EventChannel.EventSink;
import io.flutter.plugin.common.MethodChannel.Result;
import io.flutter.plugin.common.PluginRegistry;
import org.jetbrains.annotations.NotNull;

import java.util.HashMap;

public class FlutterLocation
        implements PluginRegistry.RequestPermissionsResultListener, PluginRegistry.ActivityResultListener {
    @Nullable
    public Activity activity;

    private static final int REQUEST_PERMISSIONS_REQUEST_CODE = 34;
    private static final int GPS_ENABLE_REQUEST = 0x1001;

    public FusedLocationProviderClient mFusedLocationClient;
    private SettingsClient mSettingsClient;
    private LocationRequest mLocationRequest;
    private LocationSettingsRequest mLocationSettingsRequest;
    private LocationSettingsRequestRunner locationSettingsRequestRunner;
    public LocationCallback mLocationCallback;

    @TargetApi(Build.VERSION_CODES.N)
    private OnNmeaMessageListener mMessageListener;

    private Double mLastMslAltitude;

    // Parameters of the request
    private long updateIntervalMilliseconds = 5000;
    private long fastestUpdateIntervalMilliseconds = updateIntervalMilliseconds / 2;
    private Integer locationAccuracy = Priority.PRIORITY_HIGH_ACCURACY;
    private float distanceFilter = 0f;

    public EventSink events;

    // Store result until a permission check is resolved
    public Result result;

    // Store the result for the requestService, used in ActivityResult
    private Result requestServiceResult;

    // Store result until a location is getting resolved
    public Result getLocationResult;

    private final LocationManager locationManager;
    private final Context applicationContext;
    @Nullable
    private final AndroidLocationTransportHealthState transportHealthState;

    public SparseArray<Integer> mapFlutterAccuracy = new SparseArray<Integer>() {
        {
            put(0, Priority.PRIORITY_PASSIVE);
            put(1, Priority.PRIORITY_LOW_POWER);
            put(2, Priority.PRIORITY_BALANCED_POWER_ACCURACY);
            put(3, Priority.PRIORITY_HIGH_ACCURACY);
            put(4, Priority.PRIORITY_HIGH_ACCURACY);
            put(5, Priority.PRIORITY_LOW_POWER);
        }
    };

    FlutterLocation(Context applicationContext, @Nullable Activity activity) {
        this(applicationContext, activity, null);
    }

    FlutterLocation(
            Context applicationContext,
            @Nullable Activity activity,
            @Nullable AndroidLocationTransportHealthState transportHealthState) {
        this(
                resolveApplicationContext(applicationContext),
                activity,
                LocationServices.getFusedLocationProviderClient(resolveApplicationContext(applicationContext)),
                LocationServices.getSettingsClient(resolveApplicationContext(applicationContext)),
                transportHealthState);
    }

    @VisibleForTesting
    FlutterLocation(
            Context applicationContext,
            @Nullable Activity activity,
            FusedLocationProviderClient fusedLocationClient,
            SettingsClient settingsClient) {
        this(applicationContext, activity, fusedLocationClient, settingsClient, null);
    }

    @VisibleForTesting
    FlutterLocation(
            Context applicationContext,
            @Nullable Activity activity,
            FusedLocationProviderClient fusedLocationClient,
            SettingsClient settingsClient,
            @Nullable AndroidLocationTransportHealthState transportHealthState) {
        this.applicationContext = resolveApplicationContext(applicationContext);
        this.transportHealthState = transportHealthState;
        this.activity = activity;
        this.locationManager = (LocationManager) this.applicationContext.getSystemService(Context.LOCATION_SERVICE);
        mFusedLocationClient = fusedLocationClient;
        mSettingsClient = settingsClient;
        createLocationCallback();
        createLocationRequest();
        buildLocationSettingsRequest();
        locationSettingsRequestRunner = (onSuccess, onFailure) ->
                mSettingsClient.checkLocationSettings(mLocationSettingsRequest)
                        .addOnSuccessListener(ignored -> onSuccess.run())
                        .addOnFailureListener(onFailure::onFailure);
    }

    private static Context resolveApplicationContext(Context context) {
        Context resolved = context.getApplicationContext();
        return resolved != null ? resolved : context;
    }

    void setActivity(@Nullable Activity activity) {
        this.activity = activity;
    }

    void dispose() {
        if (mFusedLocationClient != null && mLocationCallback != null) {
            mFusedLocationClient.removeLocationUpdates(mLocationCallback);
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N
                && locationManager != null
                && mMessageListener != null) {
            locationManager.removeNmeaListener(mMessageListener);
        }
        events = null;
        if (transportHealthState != null) {
            transportHealthState.setCoordinateStreamListening(false);
            transportHealthState.setLocationRequestActive(false, false);
        }
        mFusedLocationClient = null;
        mSettingsClient = null;
        locationSettingsRequestRunner = null;
    }

    @Override
    public boolean onRequestPermissionsResult(int requestCode, @NotNull String[] permissions, @NotNull int[] grantResults) {
        return onRequestPermissionsResultHandler(requestCode, permissions, grantResults);
    }

    public boolean onRequestPermissionsResultHandler(int requestCode, String[] permissions, int[] grantResults) {
        if (requestCode == REQUEST_PERMISSIONS_REQUEST_CODE && permissions.length == 1
                && permissions[0].equals(Manifest.permission.ACCESS_FINE_LOCATION)) {
            if (grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                // Checks if this permission was automatically triggered by a location request
                if (getLocationResult != null || events != null) {
                    startRequestingLocation();
                }
                if (result != null) {
                    result.success(1);
                    result = null;
                }
            } else {
                if (!shouldShowRequestPermissionRationale()) {
                    sendError("PERMISSION_DENIED_NEVER_ASK",
                            "Location permission denied forever - please open app settings", null);
                    if (result != null) {
                        result.success(2);
                        result = null;
                    }
                } else {
                    sendError("PERMISSION_DENIED", "Location permission denied", null);
                    if (result != null) {
                        result.success(0);
                        result = null;
                    }
                }
            }
            return true;
        }
        return false;

    }

    @Override
    public boolean onActivityResult(int requestCode, int resultCode, Intent data) {
        switch (requestCode) {
            case GPS_ENABLE_REQUEST:
                if (this.requestServiceResult == null) {
                    return false;
                }
                if (resultCode == Activity.RESULT_OK) {
                    this.requestServiceResult.success(1);
                } else {
                    this.requestServiceResult.success(0);
                }
                this.requestServiceResult = null;
                return true;
            default:
                return false;
        }
    }

    public void changeSettings(Integer newLocationAccuracy, Long updateIntervalMilliseconds,
                               Long fastestUpdateIntervalMilliseconds, Float distanceFilter) {
        this.locationAccuracy = newLocationAccuracy;
        this.updateIntervalMilliseconds = updateIntervalMilliseconds;
        this.fastestUpdateIntervalMilliseconds = fastestUpdateIntervalMilliseconds;
        this.distanceFilter = distanceFilter;

        createLocationCallback();
        createLocationRequest();
        buildLocationSettingsRequest();
        startRequestingLocation();
    }

    private void sendError(String errorCode, String errorMessage, Object errorDetails) {
        if (getLocationResult != null) {
            getLocationResult.error(errorCode, errorMessage, errorDetails);
            getLocationResult = null;
        }
        if (events != null) {
            events.error(errorCode, errorMessage, errorDetails);
            events = null;
        }
    }

    /**
     * Creates a callback for receiving location events.
     */
    private void createLocationCallback() {
        if (mFusedLocationClient != null && mLocationCallback != null) {
            mFusedLocationClient.removeLocationUpdates(mLocationCallback);
            mLocationCallback = null;
        }
        mLocationCallback = new LocationCallback() {
            @Override
            public void onLocationResult(LocationResult locationResult) {
                super.onLocationResult(locationResult);
                if (transportHealthState != null) {
                    transportHealthState.recordNativeDelivery();
                }
                Location location = locationResult.getLastLocation();
                HashMap<String, Object> loc = new HashMap<>();
                loc.put("latitude", location.getLatitude());
                loc.put("longitude", location.getLongitude());
                loc.put("accuracy", (double) location.getAccuracy());
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    loc.put("verticalAccuracy", (double) location.getVerticalAccuracyMeters());
                    loc.put("headingAccuracy", (double) location.getBearingAccuracyDegrees());
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    loc.put("elapsedRealtimeUncertaintyNanos", (double) location.getElapsedRealtimeUncertaintyNanos());
                }

                loc.put("provider", location.getProvider());
                final Bundle extras = location.getExtras();
                if (extras != null) {
                    loc.put("satelliteNumber", location.getExtras().getInt("satellites"));
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR2) {
                    loc.put("elapsedRealtimeNanos", (double) location.getElapsedRealtimeNanos());

                    boolean isMock;
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        isMock = location.isMock();
                    } else {
                        isMock = location.isFromMockProvider();
                    }
                    loc.put("isMock", isMock ? 1.0 : 0.0);
                } else {
                    loc.put("isMock", (double) 0);
                }

                // Using NMEA Data to get MSL level altitude
                if (mLastMslAltitude == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
                    loc.put("altitude", location.getAltitude());
                } else {
                    loc.put("altitude", mLastMslAltitude);
                }

                loc.put("speed", (double) location.getSpeed());
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    loc.put("speed_accuracy", (double) location.getSpeedAccuracyMetersPerSecond());
                }
                loc.put("heading", (double) location.getBearing());
                loc.put("time", (double) location.getTime());

                if (getLocationResult != null) {
                    getLocationResult.success(loc);
                    getLocationResult = null;
                }
                if (events != null) {
                    events.success(loc);
                }
            }
        };

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            mMessageListener = (message, timestamp) -> {
                if (message.startsWith("$")) {
                    String[] tokens = message.split(",");
                    String type = tokens[0];

                    // Parse altitude above sea level, Detailed description of NMEA string here
                    // http://aprs.gids.nl/nmea/#gga
                    if (type.startsWith("$GPGGA") && tokens.length > 9) {
                        if (!tokens[9].isEmpty()) {
                            mLastMslAltitude = Double.parseDouble(tokens[9]);
                        }
                    }
                }
            };
        }
    }

    /**
     * Sets up the location request. Android has two location request settings:
     */
    private void createLocationRequest() {
        final int priority = (this.locationAccuracy != null)
                ? this.locationAccuracy
                : Priority.PRIORITY_HIGH_ACCURACY;

        LocationRequest.Builder builder = new LocationRequest.Builder(priority, this.updateIntervalMilliseconds)
                .setMinUpdateIntervalMillis(this.fastestUpdateIntervalMilliseconds)
                .setMinUpdateDistanceMeters(this.distanceFilter);

        mLocationRequest = builder.build();
    }

    /**
     * Uses a
     * {@link com.google.android.gms.location.LocationSettingsRequest.Builder} to
     * build a {@link com.google.android.gms.location.LocationSettingsRequest} that
     * is used for checking if a device has the needed location settings.
     */
    private void buildLocationSettingsRequest() {
        LocationSettingsRequest.Builder builder = new LocationSettingsRequest.Builder();
        builder.addLocationRequest(mLocationRequest);
        mLocationSettingsRequest = builder.build();
    }

    /**
     * Return the current state of the permissions needed.
     */
    public boolean checkPermissions() {
        int locationPermissionState = ActivityCompat.checkSelfPermission(applicationContext,
                Manifest.permission.ACCESS_FINE_LOCATION);
        return locationPermissionState == PackageManager.PERMISSION_GRANTED;
    }

    public void requestPermissions() {
        if (this.activity == null) {
            result.error("MISSING_ACTIVITY", "You should not requestPermissions activation outside of an activity.", null);
            return;
        }
        if (checkPermissions()) {
            result.success(1);
            return;
        }
        ActivityCompat.requestPermissions(activity, new String[]{Manifest.permission.ACCESS_FINE_LOCATION},
                REQUEST_PERMISSIONS_REQUEST_CODE);
    }

    public boolean shouldShowRequestPermissionRationale() {
        if (activity == null) {
            return false;
        }
        return ActivityCompat.shouldShowRequestPermissionRationale(activity, Manifest.permission.ACCESS_FINE_LOCATION);
    }

    /**
     * Checks whether location services is enabled.
     */
    public boolean checkServiceEnabled() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return locationManager.isLocationEnabled();
        }

        boolean gps_enabled = locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER);
        boolean network_enabled = locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER);

        return gps_enabled || network_enabled;
    }

    public void requestService(final Result requestServiceResult) {
        if (this.activity == null) {
            requestServiceResult.error("MISSING_ACTIVITY", "You should not requestService activation outside of an activity.", null);
            return;
        }
        try {
            if (this.checkServiceEnabled()) {
                requestServiceResult.success(1);
                return;
            }
        } catch (Exception e) {
            requestServiceResult.error("SERVICE_STATUS_ERROR", "Location service status couldn't be determined", null);
            return;
        }

        this.requestServiceResult = requestServiceResult;
        mSettingsClient.checkLocationSettings(mLocationSettingsRequest).addOnFailureListener(activity,
                e -> {
                    if (e instanceof ResolvableApiException) {
                        ResolvableApiException rae = (ResolvableApiException) e;
                        int statusCode = rae.getStatusCode();
                        switch (statusCode) {
                            case LocationSettingsStatusCodes.RESOLUTION_REQUIRED:
                                try {
                                    // Show the dialog by calling startResolutionForResult(), and check the
                                    // result in onActivityResult().
                                    rae.startResolutionForResult(activity, GPS_ENABLE_REQUEST);
                                } catch (IntentSender.SendIntentException sie) {
                                    requestServiceResult.error("SERVICE_STATUS_ERROR", "Could not resolve location request",
                                            null);
                                }
                                break;
                            case LocationSettingsStatusCodes.SETTINGS_CHANGE_UNAVAILABLE:
                                requestServiceResult.error("SERVICE_STATUS_DISABLED",
                                        "Failed to get location. Location services disabled", null);
                                break;
                        }
                    } else {
                        // This should not happen according to Android documentation but it has been
                        // observed on some phones.
                        requestServiceResult.error("SERVICE_STATUS_ERROR", "Unexpected error type received", null);
                    }
                });
    }

    public void startRequestingLocation() {
        if (locationSettingsRequestRunner == null) {
            sendError("SERVICE_STATUS_ERROR", "Location settings client is unavailable", null);
            return;
        }
        locationSettingsRequestRunner.check(
                this::startLocationUpdates,
                this::handleNonInteractiveLocationSettingsFailure);
    }

    void startLocationUpdates() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            locationManager.addNmeaListener(mMessageListener, null);
        }

        if (mFusedLocationClient != null) {
            mFusedLocationClient.requestLocationUpdates(mLocationRequest, mLocationCallback, Looper.getMainLooper());
            if (transportHealthState != null) {
                transportHealthState.setLocationRequestActive(true, false);
            }
        }
    }

    void stopLocationUpdates() {
        if (mFusedLocationClient != null && mLocationCallback != null) {
            mFusedLocationClient.removeLocationUpdates(mLocationCallback);
        }
        if (transportHealthState != null) {
            transportHealthState.setLocationRequestActive(false, false);
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N
                && locationManager != null
                && mMessageListener != null) {
            locationManager.removeNmeaListener(mMessageListener);
        }
    }

    void reassertLocationUpdates() {
        if (mFusedLocationClient != null && mLocationCallback != null) {
            mFusedLocationClient.removeLocationUpdates(mLocationCallback);
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N
                && locationManager != null
                && mMessageListener != null) {
            locationManager.removeNmeaListener(mMessageListener);
        }
        startLocationUpdates();
        if (transportHealthState != null) {
            transportHealthState.setLocationRequestActive(true, true);
        }
    }

    void setCoordinateStreamListening(boolean listening) {
        if (transportHealthState != null) {
            transportHealthState.setCoordinateStreamListening(listening);
        }
    }

    private void handleNonInteractiveLocationSettingsFailure(Exception error) {
        if (error instanceof ApiException) {
            int statusCode = ((ApiException) error).getStatusCode();
            if (statusCode == LocationSettingsStatusCodes.RESOLUTION_REQUIRED
                    || statusCode == LocationSettingsStatusCodes.SETTINGS_CHANGE_UNAVAILABLE) {
                sendError("SERVICE_STATUS_DISABLED", "Location services are unavailable", null);
                return;
            }
        }
        sendError("UNEXPECTED_ERROR", error.getMessage(), null);
    }

    void setLocationSettingsRequestRunnerForTesting(LocationSettingsRequestRunner runner) {
        this.locationSettingsRequestRunner = runner;
    }

    interface LocationSettingsRequestRunner {
        void check(Runnable onSuccess, LocationSettingsFailureListener onFailure);
    }

    interface LocationSettingsFailureListener {
        void onFailure(Exception error);
    }
}
