"""Package self-hosted landing templates for GitHub Pages, without a backend."""

import argparse
from html import escape
from html.parser import HTMLParser
from pathlib import Path
from shutil import copytree


class StaticLinks(HTMLParser):
    """Edit only links in HTML source; preserve all other markup and whitespace."""

    def __init__(self, source, prefix):
        super().__init__(convert_charrefs=False)
        self.source = source
        self.prefix = prefix
        self.edits = []
        self.anchor = None
        self.lines = [0]
        for i, c in enumerate(source):
            if c == "\n":
                self.lines.append(i + 1)

    def position(self):
        line, col = self.getpos()
        return self.lines[line - 1] + col

    def handle_starttag(self, tag, attrs):
        if self.anchor is not None:
            return
        if tag == "a" and (dict(attrs).get("href") or "").rstrip("/") in ("/app", "/status"):
            self.anchor = self.position()
            return
        needs_static_marker = tag == "html" and "data-static-pages" not in dict(attrs)
        needs_link_rewrite = any(k in ("href", "src") and v and v.startswith("/") and not v.startswith("//")
                                 for k, v in attrs)
        if not needs_static_marker and not needs_link_rewrite:
            return
        fixed = []
        for k, v in attrs:
            if k in ("href", "src") and v and v.startswith("/") and not v.startswith("//"):
                v = self.prefix + v[1:]
            fixed.append(k if v is None else f'{k}="{escape(v, quote=True)}"')
        if needs_static_marker:
            fixed.append('data-static-pages="true"')
        raw = self.get_starttag_text()
        end = "/>" if raw.endswith("/>") else ">"
        self.edits.append((self.position(), self.position() + len(raw),
                           "<" + " ".join([tag, *fixed]) + end))

    def handle_endtag(self, tag):
        if tag == "a" and self.anchor is not None:
            self.edits.append((self.anchor, self.source.index(">", self.position()) + 1, ""))
            self.anchor = None

    def render(self):
        self.feed(self.source)
        self.close()
        if self.anchor is not None:
            raise ValueError("unclosed instance-only link")
        output = self.source
        for start, end, new in reversed(self.edits):
            output = output[:start] + new + output[end:]
        return output


def build(source, destination, base):
    if not base.startswith("/") or "://" in base or "//" in base or ".." in base.split("/"):
        raise ValueError("expected a root-relative Pages base path")
    prefix = base.rstrip("/") + "/"
    copytree(source, destination, dirs_exist_ok=True, ignore=lambda _, names: {"status.html"} & set(names))
    for page in destination.glob("*.html"):
        page.write_text(StaticLinks(page.read_text(encoding="utf-8"), prefix).render(), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("base")
    args = parser.parse_args()
    build(args.source, args.destination, args.base)
