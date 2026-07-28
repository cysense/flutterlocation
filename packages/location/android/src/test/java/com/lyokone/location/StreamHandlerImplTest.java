package com.lyokone.location;

import static org.junit.Assert.assertNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import android.app.Activity;

import org.junit.Test;

import io.flutter.plugin.common.EventChannel.EventSink;

public class StreamHandlerImplTest {
    @Test
    public void missingPermissionReportsErrorWithoutRequestingPermission() {
        FlutterLocation location = mock(FlutterLocation.class);
        location.activity = mock(Activity.class);
        when(location.checkPermissions()).thenReturn(false);
        EventSink sink = mock(EventSink.class);
        StreamHandlerImpl handler = new StreamHandlerImpl();
        handler.setLocation(location);

        handler.onListen(null, sink);

        verify(sink).error("PERMISSION_DENIED", "Location permission is unavailable", null);
        verify(location, never()).requestPermissions();
        verify(location, never()).startRequestingLocation();
        verify(location).setCoordinateStreamListening(false);
        assertNull(location.events);
    }

    @Test
    public void grantedPermissionStartsTheNonInteractiveSettingsCheck() {
        FlutterLocation location = mock(FlutterLocation.class);
        when(location.checkPermissions()).thenReturn(true);
        EventSink sink = mock(EventSink.class);
        StreamHandlerImpl handler = new StreamHandlerImpl();
        handler.setLocation(location);

        handler.onListen(null, sink);

        verify(location).startRequestingLocation();
        verify(location).setCoordinateStreamListening(true);
        verify(location, never()).requestPermissions();
    }

    @Test
    public void detachedActivityDoesNotBlockApplicationOwnedLocationStream() {
        FlutterLocation location = mock(FlutterLocation.class);
        location.activity = null;
        when(location.checkPermissions()).thenReturn(true);
        EventSink sink = mock(EventSink.class);
        StreamHandlerImpl handler = new StreamHandlerImpl();
        handler.setLocation(location);

        handler.onListen(null, sink);

        verify(location).startRequestingLocation();
        verify(location).setCoordinateStreamListening(true);
        verify(sink, never()).error("NO_ACTIVITY", null, null);
    }

    @Test
    public void cancelStopsNativeUpdatesAndDetachesCoordinateStream() {
        FlutterLocation location = mock(FlutterLocation.class);
        StreamHandlerImpl handler = new StreamHandlerImpl();
        handler.setLocation(location);

        handler.onCancel(null);

        verify(location).stopLocationUpdates();
        verify(location).setCoordinateStreamListening(false);
        assertNull(location.events);
    }
}
