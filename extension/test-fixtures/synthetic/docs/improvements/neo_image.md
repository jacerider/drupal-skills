# neo_image — improvement backlog

Synthetic. Covers the two pieces of cross-site data no real backlog carries yet: an `**Issue:**`
line naming the package's GitHub issue, and a site token on a planned status. The site contract
beside this fixture says this workspace is `coss`.

## Scan 2026-08-22

- **Target:** `web/modules/contrib/neo_image`, clean.

---

### Alt text is derived twice, once per formatter

**Strength:** Strong
**Where:** `src/Plugin/Field/FieldFormatter/`
**Friction:** Both formatters rebuild the same fallback chain inline.
**Change:** One resolver both consume.
**Blast radius:** internals only.
**Verified by:** unit.
**Status:** planned → docs/plans/neo-image-alt-text/ on wps — spec 2026-08-22
**Issue:** jacerider/neo_image#12

---

### The style negotiator ignores the requested width

**Strength:** Strong
**Where:** `src/StyleNegotiator.php`
**Friction:** The width argument is accepted and never read.
**Change:** Read it, or drop the argument.
**Blast radius:** internals only.
**Verified by:** unit.
**Status:** planned → `docs/plans/halted-run/` on coss (#7)
**Issue:** `jacerider/neo_image#7`

---

### A responsive source set is emitted for a single-source image

**Strength:** Moderate
**Where:** `templates/neo-image.html.twig`
**Friction:** One candidate, one `srcset` entry, and the attribute is still written.
**Change:** Omit the attribute when there is one source.
**Blast radius:** internals only.
**Verified by:** visual.
**Status:** planned → docs/plans/neo-image-single-source/ (spec 2026-08-22)

---

### Lazy-loading is opted into per formatter rather than per site

**Strength:** Worth exploring
**Where:** `src/Plugin/Field/FieldFormatter/`
**Friction:** Every formatter carries the same boolean, and they disagree.
**Change:** One site setting.
**Blast radius:** public API — a formatter setting goes away.
**Verified by:** config.
**Status:** open
