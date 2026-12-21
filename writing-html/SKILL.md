---
name: writing-html
description: Use when building, changing or reviewing HTML pages and browser apps, including static sites, generated HTML and single-page navigation. Check deep links, browser history, favicons, rich link previews and portable HTML with embedded images. Skip HTML email and embedded fragments without a document or navigation.
metadata:
  tags: "writing-html, skill, HTML, frontend, CSS, web, accessibility, metadata, links, navigation"
---

# Writing HTML

Use [writing-frontend](../writing-frontend/SKILL.md) for all front-facing
webpages. Convert existing frontends to Elm. These HTML checks apply to the
rendered result, initial document and fallback.

For documentation and reports use [writing-documentation](../writing-documentation/SKILL.md)
for format selection, JSON frontmatter, single-source publishing and the
advisory terminal check. Public preview requirements apply only to pages
intended for public sharing.

For a new page or a release review, check each applicable section. For a
targeted change, use the relevant checks and flag unrelated gaps separately.
Keep the site's existing URL conventions and deployment base.

## Can someone send this exact destination?

- Give each meaningful destination a stable URL. Use real links with usable
  `href` values so keyboard activation, Copy Link and opening in another tab
  work. Keep buttons for actions. Preserve modified clicks, downloads and
  links with another target when intercepting navigation.
- Use one route definition for links, initial load and history traversal.
  A copied URL should reconstruct the selection in a fresh browser without
  prior storage or a referrer. Validate unknown or unavailable destinations
  and handle them predictably. Preserve unrelated query parameters and
  fragments. Keep secrets, private data and transient input out of URLs.
- Prefer the project's router. With the [History API](https://developer.mozilla.org/en-US/docs/Web/API/History_API/Working_with_the_History_API),
  push a distinct user-selected destination once. Replace for corrections or
  refinements. Handle Back and Forward without pushing again. Keep the page
  title, visible selection and focus consistent. Avoid history entries for
  every animation frame, keystroke or scroll tick.
- Direct requests must work at the deployed subpath. On a static host without
  route rewrites, use real files or a query on an existing page. Fragments
  work for in-page targets but never reach a preview crawler.

## What appears in a tab or bookmark?

Set a descriptive title, document language, viewport and short description.
Link a distinctive favicon in the initial head. Check legibility at 16 and
32 pixels on light and dark tabs. Supply a PNG or ICO fallback for SVG and
a suitable touch icon for saved mobile shortcuts. Resolve asset paths from
deep pages too. A host-root favicon can belong to a different site.

## What appears when a link is pasted?

- Put [Open Graph](https://ogp.me/) title, type, canonical object URL, image
  and description in the initial HTML. Include image dimensions and alt text.
  For large cards include `twitter:card` set to `summary_large_image` and
  matching title, description, image and image alt text.
- Use absolute public HTTPS URLs for the object and image. Start with a
  1200 × 630 image with a clear central subject. Match the format to the
  receiving crawler as well as the browser. Use assets cleared for publication. Exclude private content and
  avoid exposing restricted pages or inventing a production domain.
- Serve distinct metadata in the HTTP response when destinations need
  distinct previews. For one static document, explain when every destination
  shares one card. Preserve the visitor's deep link on load. JavaScript-only
  metadata changes cannot help a client that never runs the app.

## Can a phone open a saved copy?

For a portable HTML report, make the content readable without scripts.
Embed images directly in `img src="data:image/jxl;base64,…"` when the target
viewer supports JPEG XL and the user prefers it. Use appropriately sized
images and meaningful alt text. Avoid temporary `blob:` URLs, JavaScript-only
image selection and paths to sibling files that will stay on the source
machine. Keep public preview images at their own fetchable URLs.

Open only the HTML file in a clean directory with scripting disabled at
phone width. Check that all images decode, the page fits and captions remain
readable. Distinguish a browser simulation from verification in the device's
file viewer.

## Verify the delivered page

1. Follow a nondefault link, copy the resulting URL, then open it in a new
   browser context. Check the actual destination after reload, Back and
   Forward, including the initial entry. Exercise an invalid route and a
   deployment below the domain root.
2. Inspect the HTML response before scripts run. Fetch the declared icons and
   preview anonymously and decode them. Check content type, dimensions and
   framing. An HTML fallback with status 200 can masquerade as an image.
3. Add regression coverage to the existing suite when practical. Distinguish
   verified metadata and image delivery from an actual third-party unfurl.
   Client caches can retain the old card. Never submit private URLs to
   external validators.
