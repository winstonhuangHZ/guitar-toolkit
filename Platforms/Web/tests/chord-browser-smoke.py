"""Exercise real getUserMedia → recognizer → stabilized UI with fake Chromium audio."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

HERE = Path(__file__).resolve().parent


class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


def check(browser, origin):
    for size in [(1280, 900), (390, 844)]:
        page = browser.new_page(viewport=dict(zip(('width', 'height'), size)), reduced_motion='reduce')
        failures = []
        page.on('pageerror', lambda error: failures.append(str(error)))
        page.add_init_script('''
            window.observedStreams = [];
            const real = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
            navigator.mediaDevices.getUserMedia = async (...args) => {
                const stream = await real(...args);
                window.observedStreams.push(stream);
                return stream;
            };
        ''')
        page.goto(origin + '/#chords')
        page.get_by_role('button', name='Find Chord').click()
        page.get_by_role('button', name='Start listening').click()
        result = page.locator('.cf-result strong')
        status = page.locator('.cf-result span')
        expect(result).to_have_text('C', timeout=11_000)
        expect(result).to_have_text('—', timeout=6_000)
        expect(status).to_contain_text('No signal', timeout=4_000)
        expect(result).to_have_text('Dm', timeout=6_000)
        page.get_by_role('link', name='Tuner', exact=True).click()
        expect(page.get_by_role('heading', name='Tuner', exact=True)).to_be_visible()
        page.wait_for_function('''() => observedStreams.length === 1
            && observedStreams.every(s => s.getTracks().every(t => t.readyState === 'ended'))''')
        assert not failures, failures
        print(f'{size[0]} × {size[1]}: C → silence clears label → Dm → navigation stops microphone')
        page.close()


def main():
    with tempfile.TemporaryDirectory(prefix='chord-browser-') as temp:
        wav = Path(temp) / 'changes.wav'
        subprocess.run([sys.executable, str(HERE / 'chord-browser-fixture.py'), str(wav)], check=True)
        handler = partial(QuietHandler, directory=str(HERE.parent))
        with ThreadingHTTPServer(('127.0.0.1', 0), handler) as server, sync_playwright() as playwright:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                browser = playwright.chromium.launch(executable_path=os.environ.get('CHROMIUM_PATH'), args=[
                    '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream',
                    f'--use-file-for-fake-audio-capture={wav}',
                ])
                try:
                    check(browser, 'http://127.0.0.1:' + str(server.server_port))
                finally:
                    browser.close()
            finally:
                server.shutdown()


if __name__ == '__main__':
    main()
