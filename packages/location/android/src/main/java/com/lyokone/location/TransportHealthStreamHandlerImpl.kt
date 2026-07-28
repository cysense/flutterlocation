package com.lyokone.location

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

internal class TransportHealthStreamHandlerImpl : EventChannel.StreamHandler {
    private var channel: EventChannel? = null
    private var service: FlutterLocationService? = null
    private var eventSink: EventChannel.EventSink? = null

    fun startListening(messenger: BinaryMessenger) {
        stopListening()
        channel = EventChannel(messenger, "lyokone/locationtransporthealth").also {
            it.setStreamHandler(this)
        }
    }

    fun stopListening() {
        service?.setTransportHealthEventSink(null)
        channel?.setStreamHandler(null)
        channel = null
        eventSink = null
        service = null
    }

    fun setService(service: FlutterLocationService?) {
        this.service?.setTransportHealthEventSink(null)
        this.service = service
        service?.setTransportHealthEventSink(eventSink)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        eventSink = events
        service?.setTransportHealthEventSink(events)
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        service?.setTransportHealthEventSink(null)
    }
}
