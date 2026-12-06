"""Render the provided Stitch HTML at a 412 × 884 CSS viewport using Edge CDP."""
import base64
import json
import pathlib
import subprocess
import tempfile
import time
import urllib.request

import websocket

ROOT = pathlib.Path(__file__).resolve().parents[2]
EXPORT = ROOT / "design/stitch/stitch_skychat_liquid_glass_redesign"
EDGE = pathlib.Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")


def render(profile):
    process = subprocess.Popen(
        [str(EDGE), "--headless=new", "--disable-gpu", "--no-first-run",
         "--remote-debugging-port=0", "--remote-allow-origins=*",
         f"--user-data-dir={profile}", "about:blank"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    try:
        port_file = pathlib.Path(profile) / "DevToolsActivePort"
        for _ in range(100):
            if port_file.exists():
                break
            time.sleep(.1)
        port = port_file.read_text().splitlines()[0]
        with urllib.request.urlopen(f"http://localhost:{port}/json/list") as response:
            targets = json.load(response)
        target = next(item for item in targets if item["type"] == "page")
        ws = websocket.create_connection(target["webSocketDebuggerUrl"], timeout=25)
        index = 0

        def command(method, **params):
            nonlocal index
            index += 1
            ws.send(json.dumps(dict(id=index, method=method, params=params)))
            while True:
                reply = json.loads(ws.recv())
                if reply.get("id") == index:
                    if "error" in reply:
                        raise RuntimeError(reply["error"])
                    return reply.get("result", {})

        command("Emulation.setDeviceMetricsOverride", width=412, height=884,
                deviceScaleFactor=1, mobile=True)
        for page in sorted(EXPORT.glob("*/code.html")):
            command("Page.navigate", url=page.as_uri())
            command("Runtime.evaluate", expression="document.fonts.ready",
                    awaitPromise=True)
            result = command("Runtime.evaluate",
                expression="document.readyState === 'complete' && typeof tailwind !== 'undefined'",
                returnByValue=True)
            if not result["result"].get("value"):
                time.sleep(2)
            result = command("Page.captureScreenshot", format="png", captureBeyondViewport=False)
            path = pathlib.Path(__file__).with_name(f"reference-{page.parent.name}.png")
            path.write_bytes(base64.b64decode(result["data"]))
            print(path.name)
        ws.close()
    finally:
        process.terminate()
        process.wait(timeout=15)


if __name__ == "__main__":
    render(tempfile.mkdtemp(prefix="skychat-stitch-"))
