"""Run: python -m pip install playwright; python -m playwright install chromium;
python test/landing/hero_smoke.py. Set CHROMIUM_PATH to use a system browser.
"""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
from threading import Thread

from playwright.sync_api import sync_playwright

LANDING = Path(__file__).resolve().parents[2] / "landing"


class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def check(browser, url, width, reduced, js):
    context = browser.new_context(
        viewport={"width": width, "height": 850},
        has_touch=width < 700, is_mobile=width < 700,
        reduced_motion="reduce" if reduced else "no-preference",
        java_script_enabled=js,
    )
    try:
        page = context.new_page()
        errors = []
        page.on("pageerror", lambda exc: errors.append(str(exc)))
        page.goto(url, wait_until="load")
        page.get_by_role("heading", level=1, name="Find the moment a decision was made.").wait_for()
        assert page.locator(".hero").get_by_role("link", name="Download NeoRecall").get_attribute("href") == "downloads.html"
        assert page.locator("body").evaluate("(e) => e.scrollWidth <= innerWidth")
        question = page.get_by_text("Which design did we pick?", exact=True)
        question.focus()
        page.keyboard.press("Enter")
        evidence = page.get_by_text("Let’s go with the smaller enclosure.", exact=False)
        assert evidence.is_visible()
        assert not page.locator(".recall-notebook").get_by_text("I’ll send the revised dimensions", exact=False).is_visible()
        assert page.locator("details[open] .recall-wave").is_visible()
        if reduced:
            assert page.locator("details[open] use").evaluate("(e) => getComputedStyle(e).animationName") == "none"
            assert evidence.evaluate("(e) => getComputedStyle(e.parentElement).animationName") == "none"
        if not js:
            assert page.locator("#why .big-line").evaluate("(e) => +getComputedStyle(e).opacity") == 1
        assert not errors, errors
    finally:
        context.close()


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 0), partial(QuietHandler, directory=LANDING)) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            with sync_playwright() as pw:
                browser = pw.chromium.launch(executable_path=os.environ.get("CHROMIUM_PATH"))
                try:
                    for case in [(320, False, True), (390, True, True), (390, False, False), (1440, False, True)]:
                        check(browser, f"http://127.0.0.1:{server.server_port}/", *case)
                        print("Passed:", case)
                finally:
                    browser.close()
        finally:
            server.shutdown()
