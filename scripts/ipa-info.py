import plistlib
import sys
import zipfile


def read_info(path):
    with zipfile.ZipFile(path) as z:
        with z.open("Payload/Monochrome.app/Info.plist") as f:
            return plistlib.load(f)


if __name__ == "__main__":
    for path in sys.argv[1:]:
        try:
            pl = read_info(path)
            print(f"{path}\n  bundle: {pl.get('CFBundleIdentifier')}\n  version: {pl.get('CFBundleShortVersionString')} ({pl.get('CFBundleVersion')})")
        except Exception as error:  # noqa: BLE001
            print(f"{path}: could not read Info.plist: {error}")
