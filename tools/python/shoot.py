"""Dev helper: load a page in headless Brave/Chrome, print console messages and
errors, run optional JS, and save a screenshot.

  python tools/python/shoot.py URL out.png [--wait 6] [--js "expr"] [--size 1400x900]

Starts its own headless browser with a throwaway profile and stops it after.
"""
import argparse, base64, json, os, shutil, subprocess, sys, tempfile, time, urllib.request

import websocket  # websocket-client

BROWSERS = ["/Applications/Brave Browser.app/Contents/MacOS/Brave Browser",
            "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("url"); p.add_argument("out")
    p.add_argument("--wait", type=float, default=6)
    p.add_argument("--js", action="append", default=[], help="JS to evaluate after load (repeatable)")
    p.add_argument("--after", type=float, default=2, help="seconds to wait after each --js")
    p.add_argument("--size", default="1400x900")
    p.add_argument("--downloads", help="folder where page downloads (e.g. Save figure) are written")
    p.add_argument("--drag", action="append", default=[], help="mouse drag x0,y0,x1,y1[,shift] (repeatable)")
    a = p.parse_args()
    exe = next((b for b in BROWSERS if os.path.exists(b)), None)
    if not exe:
        sys.exit("no Chromium-based browser found")
    w, h = a.size.split("x")
    prof = tempfile.mkdtemp(prefix="ace-shoot-")
    port = 9333
    proc = subprocess.Popen([exe, "--headless=new", "--disable-gpu", "--no-first-run", f"--user-data-dir={prof}",
                             f"--remote-debugging-port={port}", f"--remote-allow-origins=http://127.0.0.1:{port}", f"--window-size={w},{h}", "about:blank"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(50):
            try:
                tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{port}/json"))
                page = next(t for t in tabs if t["type"] == "page")
                break
            except Exception:
                time.sleep(0.2)
        ws = websocket.create_connection(page["webSocketDebuggerUrl"], timeout=30)
        n = [0]

        def send(method, **params):
            n[0] += 1
            ws.send(json.dumps({"id": n[0], "method": method, "params": params}))
            while True:
                msg = json.loads(ws.recv())
                if msg.get("id") == n[0]:
                    return msg.get("result", {})
                log(msg)

        def log(msg):
            m = msg.get("method")
            if m == "Runtime.consoleAPICalled":
                args = " ".join(str(x.get("value", x.get("description", ""))) for x in msg["params"]["args"])
                print(f"[console.{msg['params']['type']}] {args}")
            elif m == "Runtime.exceptionThrown":
                d = msg["params"]["exceptionDetails"]
                print(f"[exception] {d.get('exception', {}).get('description', d.get('text'))}")
            elif m == "Log.entryAdded":
                e = msg["params"]["entry"]
                if e["level"] in ("error", "warning"):
                    print(f"[{e['level']}] {e['text']} {e.get('url', '')}")

        send("Runtime.enable"); send("Log.enable"); send("Page.enable")
        if a.downloads:
            send("Browser.setDownloadBehavior", behavior="allow", downloadPath=os.path.abspath(a.downloads))
        send("Emulation.setDeviceMetricsOverride", width=int(w), height=int(h), deviceScaleFactor=1, mobile=False)
        send("Page.navigate", url=a.url)

        def pump(seconds):
            end = time.time() + seconds
            ws.settimeout(0.2)
            while time.time() < end:
                try:
                    log(json.loads(ws.recv()))
                except websocket.WebSocketTimeoutException:
                    pass
            ws.settimeout(30)

        pump(a.wait)
        for spec in a.drag:            # real mouse drags: "x0,y0,x1,y1[,shift]"
            v = spec.split(",")
            x0, y0, x1, y1 = map(float, v[:4])
            mods = 8 if len(v) > 4 and v[4] == "shift" else 0
            send("Input.dispatchMouseEvent", type="mouseMoved", x=x0, y=y0, modifiers=mods)
            send("Input.dispatchMouseEvent", type="mousePressed", x=x0, y=y0, button="left", clickCount=1, modifiers=mods)
            for k in range(1, 11):
                send("Input.dispatchMouseEvent", type="mouseMoved", x=x0 + (x1 - x0) * k / 10,
                     y=y0 + (y1 - y0) * k / 10, button="left", buttons=1, modifiers=mods)
            send("Input.dispatchMouseEvent", type="mouseReleased", x=x1, y=y1, button="left", clickCount=1, modifiers=mods)
            print("[drag]", spec)
            pump(a.after)
        for js in a.js:
            r = send("Runtime.evaluate", expression=js, awaitPromise=True, returnByValue=True)
            print("[js]", js[:60], "->", json.dumps(r.get("result", {}).get("value"))[:200000])
            pump(a.after)
        shot = send("Page.captureScreenshot", format="png")
        with open(a.out, "wb") as f:
            f.write(base64.b64decode(shot["data"]))
        print("saved", a.out)
    finally:
        proc.terminate()
        try:
            proc.wait(5)
        except Exception:
            proc.kill()
        shutil.rmtree(prof, ignore_errors=True)


if __name__ == "__main__":
    main()
