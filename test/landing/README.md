# Testing the landing page

The hero uses native HTML disclosure controls. The question, answer and source
stay in the same document order without a script, network request, custom focus
management or animation timer. Supporting browsers keep one example open at a
time; older browsers can still open questions independently. The original SVG waveform draws once before the timestamp is revealed; this short
transition runs only when the visitor allows motion. The existing stylesheet
provides the typography, spacing and color tokens.

No animation library, stock media or new font has been introduced. The examples
are original fictional conversations; the existing self-hosted Fraunces, Inter
and IBM Plex Mono font licenses are in `landing/fonts/OFL.txt`. A video or
prerendered frame sequence would add bytes and need a separate accessible control.

Run `python test/landing/hero_smoke.py` with Playwright and its Chromium installed,
or set `CHROMIUM_PATH` to an installed Chromium binary. It serves the real page
over loopback and checks keyboard selection, responsive layout, reduced motion,
and content without JavaScript. Also check a physical phone before release:
cold-load the page, open the second answer and verify the source is readable,
scroll through the story, and repeat with the OS reduced-motion setting.
