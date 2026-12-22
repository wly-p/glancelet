"""Find the Nano's serial port. Set NANO_PORT when several boards are connected."""
import glob, os
Import("env")  # noqa: F821  provided by PlatformIO

ports = [p for pat in ("usbserial", "wchusbserial", "usbmodem") for p in sorted(glob.glob(f"/dev/cu.{pat}*"))]
port = os.environ.get("NANO_PORT") or (ports[0] if len(ports) == 1 else None)
if port:
    env.Replace(UPLOAD_PORT=port, MONITOR_PORT=port)  # noqa: F821
elif len(ports) > 1:
    print("Several serial ports found; set NANO_PORT to one of:", ", ".join(ports))
