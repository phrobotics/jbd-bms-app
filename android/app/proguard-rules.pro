# Keep usb_serial and the vendored usb-serial-for-android drivers.
# UsbSerialProber looks drivers up by class name, so R8 must not strip them.
-keep class dev.bessems.usbserial.** { *; }
-keep class dev.bessems.usbserial.vendored.driver.** { *; }
