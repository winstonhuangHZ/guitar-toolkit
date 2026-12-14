"""Run from Platforms/Web. Injected votes test presentation only, not DSP."""
import os
import threading
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from playwright.sync_api import sync_playwright, expect

def wait(page,expr):
    for _ in range(100):
        if page.evaluate(expr): return
        page.wait_for_timeout(40)
    raise AssertionError(expr)

server = ThreadingHTTPServer(('127.0.0.1',0), SimpleHTTPRequestHandler)
threading.Thread(target=server.serve_forever,daemon=True).start()
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=os.environ.get('CHROMIUM'),args=[
        '--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream'])
    for width,height in [(1280,900),(320,568)]:
        page=browser.new_page(viewport=dict(width=width,height=height))
        page.set_default_timeout(4000)
        page.route('**/chord-detector.js',lambda route:route.fulfill(
            content_type='application/javascript',
            body="export const createDetector=()=>()=>window.vote"))
        page.add_init_script("""
          window.tracks=[];
          const media=navigator.mediaDevices;
          const capture=media.getUserMedia.bind(media);
          media.getUserMedia=async opts=>{
            const stream=await capture(opts);
            tracks.push(...stream.getTracks());
            if(window.defer)await new Promise(resolve=>window.release=resolve);
            return stream;
          };
          AnalyserNode.prototype.getFloatTimeDomainData=b=>b.fill(window.level||0);
        """)
        page.goto(f'http://127.0.0.1:{server.server_port}/#chords')
        page.locator('[data-action=check]').click()
        wait(page,'tracks.length===1')
        page.locator('.cc-modes button:last-child').click()
        wait(page,'tracks[0].readyState==="ended"')
        page.locator('.cf-panel button').click()
        status=page.locator('.cf-result span')
        name=page.locator('.cf-result strong')
        expect(status).to_contain_text('No signal')
        page.evaluate('window.level=.05')
        expect(status).to_contain_text('Uncertain')
        page.evaluate('window.vote={root:1,quality:"minorMajorSeventh",confidence:.8}')
        expect(name).to_have_text('C♯m(maj7)')
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
        assert name.evaluate('n=>n.scrollWidth<=n.parentElement.clientWidth')
        if os.environ.get('CAPTURE'):
            page.screenshot(path=f'/tmp/finder-{width}.png')
        page.evaluate('window.level=0')
        expect(name).to_have_text('—')
        page.locator('.cf-panel button').click()
        expect(status).to_have_text('Ready to listen')
        page.evaluate('window.defer=true')
        page.locator('.cf-panel button').click()
        wait(page,'!!window.release')
        page.locator('.cc-modes button:first-child').click()
        page.evaluate('window.release()')
        wait(page,'tracks.length===3 && tracks.every(t=>t.readyState==="ended")')
        page.close()
    browser.close()
server.shutdown()
