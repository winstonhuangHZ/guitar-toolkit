"""Browser-level checks. See browser.md; no real microphone or external service needed."""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import tempfile
import threading
import wave
from collections import Counter
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from importlib.metadata import version
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

WEB = Path(__file__).resolve().parents[1]
PROFILES = {
    "desktop": (1280, 900, False, "dark", 1),
    "phone": (390, 844, True, "light", 1),
    "compact": (320, 568, True, "dark", 1),
    "reflow": (640, 400, False, "light", 2),
}
# Collect observations only. Don't synthesize a pitch estimate or stub the detector.
MONITOR = """
window.probe = {starts: [], tracks: []};
const capture = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
navigator.mediaDevices.getUserMedia = async (...a) => {
  const stream = await capture(...a);
  probe.tracks.push(...stream.getAudioTracks());
  return stream;
};
const start = OscillatorNode.prototype.start;
OscillatorNode.prototype.start = function (...a) {
  probe.starts.push({hz: this.frequency.value, time: a[0]});
  return start.apply(this, a);
};
"""


class StaticSite(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


def fixture(file):
    """A looping 110 Hz (A2) sine, 48 kHz, mono, signed 16-bit PCM."""
    with wave.open(str(file), "wb") as out:
        out.setparams((1, 2, 48_000, 0, "NONE", "not compressed"))
        out.writeframes(b"".join(
            struct.pack("<h", round(8000 * math.sin(2 * math.pi * 110 * i / 48_000)))
            for i in range(48_000)
        ))


def run_profile(browser, origin, name, out):
    width, height, touch, scheme, scale = PROFILES[name]
    ctx = browser.new_context(
        viewport={"width": width, "height": height}, has_touch=touch, is_mobile=touch,
        device_scale_factor=scale, color_scheme=scheme, locale="en-US",
        reduced_motion="reduce" if name != "desktop" else "no-preference",
    )
    ctx.add_init_script(MONITOR)
    page = ctx.new_page()
    page.set_default_timeout(5500)
    cdp = ctx.new_cdp_session(page)
    errors, stats, requests = [], {}, set()
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.on("console", lambda msg: errors.append(msg.text) if msg.type == "error" else None)
    page.on("response", lambda r: errors.append(f"{r.status}: {r.url}") if r.status >= 400 else None)
    page.on("websocket", lambda s: errors.append(f"Unexpected WebSocket: {s.url}"))

    def guard(route):
        req = route.request
        if req.url.startswith(("data:", "blob:")):
            return route.continue_()
        if not req.url.startswith(origin + "/") or req.method != "GET" or req.post_data is not None:
            errors.append(f"Unexpected request: {req.method} {req.url}")
            return route.abort()
        requests.add(req.url[len(origin):])
        return route.continue_()
    ctx.route("**/*", guard)

    def click(selector):
        target = page.locator(selector)
        target.tap() if touch else target.click()

    def permissions():
        # Intentionally reject once, then hold back real Chromium test streams
        # until the user has cancelled or already switched to another tool.
        page.evaluate("""() => {
          const media = navigator.mediaDevices;
          probe.get = media.getUserMedia;
          media.getUserMedia = async () => {throw new DOMException("Denied", "NotAllowedError")};
        }""")
        mic = page.locator("[data-tuner=mic]")
        click("[data-tuner=mic]")
        expect(page.get_by_text("Microphone access is blocked", exact=False)).to_be_visible()
        expect(mic).to_contain_text("Start listening")
        page.evaluate("""() => {
          navigator.mediaDevices.getUserMedia = async (...a) => {
            const stream = await probe.get(...a);
            return new Promise(resolve => {probe.grant = () => resolve(stream)});
          };
        }""")
        for leave in (False, True):
            page.evaluate("probe.grant = null")
            click("[data-tuner=mic]")
            page.wait_for_function("() => !!probe.grant")
            expect(mic).to_contain_text("Cancel")
            if leave:
                switch("setup")
            else:
                click("[data-tuner=mic]")
            page.evaluate("probe.grant()")
            released()
            if leave:
                switch("tuner")
            expect(mic).to_contain_text("Start listening")
        page.evaluate("() => {navigator.mediaDevices.getUserMedia = probe.get}")

    def capture(label):
        page.evaluate("document.fonts.ready")
        page.wait_for_function("() => Array.from(document.querySelectorAll('link[rel=stylesheet]')).every(e => !!e.sheet)")
        page.evaluate("() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))")
        dimensions = page.evaluate("""() => ({
            width: document.documentElement.clientWidth,
            scrollWidth: document.documentElement.scrollWidth,
            mainOverflow: document.querySelector('main').scrollWidth - document.querySelector('main').clientWidth,
            theme: document.documentElement.dataset.theme,
            reducedMotion: matchMedia('(prefers-reduced-motion: reduce)').matches
        })""")
        nodes = cdp.send("Accessibility.getFullAXTree")["nodes"]
        roles = Counter()
        for node in nodes:
            role = node.get("role", {}).get("value")
            if node.get("ignored") or role not in {
                "button", "textbox", "searchbox", "slider", "spinbutton", "combobox",
                "checkbox", "radio", "link", "switch", "tab"
            }:
                continue
            roles[role] += 1
            if not node.get("name", {}).get("value", "").strip():
                errors.append(f"{label}: unnamed {role}")
        stats[label] = {**dimensions, "controls": dict(roles)}
        page.evaluate("window.scrollTo(0,0)")
        page.screenshot(path=out / f"{name}-{label}.png", animations="disabled")
        if dimensions["width"] != width or dimensions["scrollWidth"] > width + 1 or dimensions["mainOverflow"] > 1:
            errors.append(f"{label}: horizontal overflow {dimensions}")

    def ready(tool):
        expect(page.locator(f'nav a[href="#{tool}"]')).to_have_attribute("aria-current", "page")
        page.locator({"tuner": "[data-tuner=mic]", "chords": "[data-action=play]",
                      "practice": "[data-pr=tap]", "setup": '[data-step="1"]'}[tool]).wait_for()

    def switch(tool):
        click(f'nav a[href="#{tool}"]')
        ready(tool)

    def released():
        page.wait_for_function("() => probe.tracks.length > 0 && probe.tracks.every(t => t.readyState === 'ended')")

    try:
        page.goto(origin + "/")
        ready("tuner")
        assert page.evaluate("probe.tracks.length") == 0
        assert page.evaluate("isSecureContext")
        permissions()
        if touch:
            click("[data-settings]:visible")
        else:
            page.keyboard.press("Alt+,")
        expect(page.locator("dialog")).to_be_visible()
        page.locator(f'input[name=theme][value={scheme}]').locator("..").click()
        page.keyboard.press("Escape")
        expect(page.locator("dialog")).not_to_be_visible()
        expect(page.locator("html")).to_have_attribute("data-theme", scheme)
        click("[data-tuner=mic]")
        expect(page.locator("[data-tuner=note]")).to_have_text("A2")
        page.wait_for_timeout(750)  # Skip the partially filled capture window.
        expect(page.locator("[data-tuner=direction]")).to_have_text("In tune")
        capture("tuner")
        click("[data-tuner=mic]")
        released()
        click("[data-tuner=mic]")
        page.wait_for_function("() => probe.tracks.some(t => t.readyState === 'live')")
        if touch:
            switch("chords")
        else:
            page.keyboard.press("Alt+2")
            ready("chords")
        released()
        search = page.get_by_role("searchbox")
        search.fill("F#")
        search.press("Enter")
        expect(page.locator(".cc-card strong")).to_have_text("F♯")
        capture("chords")
        sounding = page.locator(".cc-row [data-note]").count()
        assert 3 <= sounding <= 6
        before = page.evaluate("probe.starts.length")
        click("[data-action=play]")
        page.wait_for_function("n => probe.starts.length >= n", arg=before+sounding)
        notes = page.evaluate("n => probe.starts.slice(n)", before)
        assert len(notes) == sounding, notes
        assert all(a["time"] < b["time"] for a, b in zip(notes, notes[1:])), notes
        click('.cc-neck [data-note]:first-of-type')
        page.wait_for_function("n => probe.starts.length > n", arg=before+sounding)
        switch("practice")
        click('[data-meter="7/8"]')
        expect(page.locator(".pr-pulses > span")).to_have_count(7)
        click("[data-pr=tap]")
        page.wait_for_timeout(350)
        click("[data-pr=tap]")
        bpm = int(page.locator(".pr-bpm strong").inner_text())
        assert 30 <= bpm <= 260 and bpm != 90, bpm
        before = page.evaluate("probe.starts.length")
        click("[data-pr=start]")
        page.wait_for_function("n => probe.starts.length >= n + 2", arg=before)
        capture("metronome")
        click("[data-pr=start]")
        expect(page.locator(".pr-beat")).to_have_text("Stopped")
        n = page.evaluate("probe.starts.length")
        page.wait_for_timeout(450)
        assert page.evaluate("probe.starts.length") == n, "metronome kept scheduling clicks"
        click('[data-mode="1"]')
        click('[data-pos="1:5"]')
        hits = page.locator("[data-score=hits]")
        expect(hits).to_have_text("1 / 4")
        click('[data-pos="1:5"]')
        expect(hits).to_have_text("1 / 4")
        capture("hunt")
        click('[data-mode="2"]')
        click("[data-pr=start]")
        if touch:
            click("[data-pr=answer0]")
        else:
            page.keyboard.press("1")
        expect(page.locator("[data-score=n]")).to_have_text("2")
        click("[data-pr=pause]")
        click("[data-pr=resume]")
        expect(page.locator("[data-score=n]")).to_have_text("2")
        capture("attack")
        click("[data-pr=end]")
        click('[data-mode="3"]')
        before = page.evaluate("probe.starts.length")
        click("[data-pr=start]")
        expect(page.locator("[data-pr=higher]")).to_be_enabled()
        pair = page.evaluate("n => probe.starts.slice(n)", before)
        assert len(pair) == 2 and pair[0]["hz"] != pair[1]["hz"], pair
        capture("pitch")
        answer = "higher" if pair[1]["hz"] > pair[0]["hz"] else "lower"
        click(f"[data-pr={answer}]")
        expect(page.locator("[data-score=right]")).to_have_text("1")
        click("[data-pr=end]")
        switch("setup")
        click('[data-step="1"]')
        field = page.locator('[data-point="relief"]')
        field.fill("2")
        expect(page.locator("[data-guidance]")).to_contain_text("Unusually large gap")
        field.blur()
        capture("setup")
        page.reload()
        ready("setup")
        expect(page.locator("html")).to_have_attribute("data-theme", scheme)
        expect(field).to_have_value("2")
        expect(page.locator("[data-guidance]")).to_contain_text("Unusually large gap")
        field.fill("0.25")
        expect(page.locator("[data-guidance]")).not_to_contain_text("Unusually large gap")
        assert not errors, errors
        print(f"{name}: PASS ({width}×{height}; {len(requests)} distinct local resources)", flush=True)
    except Exception:
        page.screenshot(path=out / f"{name}-failure.png", full_page=True)
        print(f"{name} errors: {errors}", flush=True)
        raise
    finally:
        (out / f"{name}.json").write_text(json.dumps({
            "browser": browser.version, "playwright": version("playwright"),
            "views": stats, "errors": errors, "resourcePaths": sorted(requests),
        }, indent=2) + "\n")
        ctx.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chromium", default=os.getenv("CHROMIUM_PATH"))
    parser.add_argument("--out", type=Path)
    parser.add_argument("--profile", choices=list(PROFILES), action="append")
    args = parser.parse_args()
    out = args.out or Path(tempfile.mkdtemp(prefix="guitar-toolkit-web-"))
    out.mkdir(parents=True, exist_ok=True)
    print(f"Evidence: {out.resolve()}", flush=True)
    with tempfile.TemporaryDirectory() as scratch, sync_playwright() as p:
        sound = Path(scratch).resolve() / "test-a2.wav"
        fixture(sound)
        browser = p.chromium.launch(executable_path=args.chromium, args=[
            "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream",
            f"--use-file-for-fake-audio-capture={sound}",
        ])
        with ThreadingHTTPServer(("127.0.0.1", 0), partial(StaticSite, directory=str(WEB))) as srv:
            threading.Thread(target=srv.serve_forever, daemon=True).start()
            try:
                for profile in args.profile or PROFILES:
                    run_profile(browser, f"http://127.0.0.1:{srv.server_port}", profile, out)
            finally:
                srv.shutdown()
                browser.close()


if __name__ == "__main__":
    main()
