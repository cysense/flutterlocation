package com.lyokone.location;

import static org.junit.Assert.assertNull;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import android.app.Activity;
import android.content.Context;
import android.location.LocationManager;

import com.google.android.gms.common.api.ApiException;
import com.google.android.gms.common.api.Status;
import com.google.android.gms.location.LocationSettingsStatusCodes;
import com.google.android.gms.location.FusedLocationProviderClient;
import com.google.android.gms.location.SettingsClient;

import org.junit.Before;
import org.junit.Test;

import io.flutter.plugin.common.EventChannel.EventSink;

public class FlutterLocationNonInteractiveTest {
    private FlutterLocation location;

    @Before
    public void setUp() {
        Context context = mock(Context.class);
        when(context.getSystemService(Context.LOCATION_SERVICE)).thenReturn(mock(LocationManager.class));
        location = spy(new FlutterLocation(
                context,
                mock(Activity.class),
                mock(FusedLocationProviderClient.class),
                mock(SettingsClient.class)));
        doNothing().when(location).startLocationUpdates();
    }

    @Test
    public void detachedActivityStillStartsApplicationOwnedUpdates() {
        EventSink sink = mock(EventSink.class);
        location.events = sink;
        location.setActivity(null);
        location.setLocationSettingsRequestRunnerForTesting((onSuccess, onFailure) -> onSuccess.run());

        location.startRequestingLocation();

        verify(location).startLocationUpdates();
    }

    @Test
    public void lateResolutionRequiredReportsServiceDisabledWithoutStartingUpdates() {
        EventSink sink = mock(EventSink.class);
        location.events = sink;
        location.setLocationSettingsRequestRunnerForTesting((onSuccess, onFailure) ->
                onFailure.onFailure(new ApiException(
                        new Status(LocationSettingsStatusCodes.RESOLUTION_REQUIRED))));

        location.startRequestingLocation();

        verify(sink).error(
                "SERVICE_STATUS_DISABLED",
                "Location services are unavailable",
                null);
        verify(location, never()).startLocationUpdates();
        assertNull(location.events);
    }

    @Test
    public void settingsUnavailableReportsServiceDisabledWithoutFallbackUpdates() {
        EventSink sink = mock(EventSink.class);
        location.events = sink;
        location.setLocationSettingsRequestRunnerForTesting((onSuccess, onFailure) ->
                onFailure.onFailure(new ApiException(
                        new Status(LocationSettingsStatusCodes.SETTINGS_CHANGE_UNAVAILABLE))));

        location.startRequestingLocation();

        verify(sink).error(
                "SERVICE_STATUS_DISABLED",
                "Location services are unavailable",
                null);
        verify(location, never()).startLocationUpdates();
        assertNull(location.events);
    }

    @Test
    public void restoredSettingsStartUpdatesWithoutReusingTheFailedSink() {
        EventSink failedSink = mock(EventSink.class);
        location.events = failedSink;
        location.setLocationSettingsRequestRunnerForTesting((onSuccess, onFailure) ->
                onFailure.onFailure(new ApiException(
                        new Status(LocationSettingsStatusCodes.RESOLUTION_REQUIRED))));
        location.startRequestingLocation();
        assertNull(location.events);

        EventSink restoredSink = mock(EventSink.class);
        location.events = restoredSink;
        location.setLocationSettingsRequestRunnerForTesting((onSuccess, onFailure) -> onSuccess.run());

        location.startRequestingLocation();

        verify(location).startLocationUpdates();
        verify(restoredSink, never()).error(
                org.mockito.ArgumentMatchers.anyString(),
                org.mockito.ArgumentMatchers.anyString(),
                isNull());
    }
}
