import subprocess
import sys
import tempfile
import unittest
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlsplit

ROOT = Path(__file__).resolve().parents[2]


class Links(HTMLParser):
    def __init__(self, page):
        super().__init__()
        self.urls = []
        self.feed(page.read_text())

    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key in ("href", "src") and value:
                self.urls.append(value)


class PagesLandingTests(unittest.TestCase):
    def test_static_navigation_without_javascript(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = Path(tmp) / "site"
            subprocess.run([sys.executable, str(ROOT / "scripts/build-pages-landing.py"),
                            str(ROOT / "landing"), str(site), "/NeoRecall/"], check=True)
            for name in ("index.html", "downloads.html", "404.html"):
                urls = Links(site / name).urls
                self.assertTrue(urls)
                self.assertFalse(any(urlsplit(url).path.rstrip("/") in ("/status", "/app", "/NeoRecall/status", "/NeoRecall/app")
                                     for url in urls), name)
            self.assertFalse((site / "status.html").exists())
            # On Pages the 404 document is returned at the originally requested
            # URL: relative resources alone also fail on nested unknown routes.
            origin = "https://example.test/NeoRecall/missing/deep/page"
            resolved = [urlsplit(urljoin(origin, url)).path for url in Links(site / "404.html").urls]
            self.assertIn("/NeoRecall/", resolved)
            for path in ("/NeoRecall/css/site.css", "/NeoRecall/css/lost.css", "/NeoRecall/assets/logo.svg"):
                self.assertIn(path, resolved)
                self.assertTrue((site / path.removeprefix("/NeoRecall/")).is_file())

    def test_custom_domain_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = Path(tmp) / "site"
            subprocess.run([sys.executable, str(ROOT / "scripts/build-pages-landing.py"),
                            str(ROOT / "landing"), str(site), "/"], check=True)
            # Rebuilding into an existing output directory should succeed.
            subprocess.run([sys.executable, str(ROOT / "scripts/build-pages-landing.py"),
                            str(ROOT / "landing"), str(site), "/"], check=True)
            urls = Links(site / "404.html").urls
            self.assertIn("/css/site.css", urls)
            self.assertIn("/", urls)
            self.assertNotIn("/app", urls)
            self.assertIn('data-static-pages="true"', (site / "downloads.html").read_text(encoding="utf-8"))

    def test_selfhosted_sources_still_have_backend_routes(self):
        for name in ("index.html", "downloads.html"):
            urls = Links(ROOT / "landing" / name).urls
            self.assertIn("/status", urls)
            self.assertIn("/app/", urls)
        self.assertTrue((ROOT / "landing/status.html").is_file())


if __name__ == "__main__":
    unittest.main()
