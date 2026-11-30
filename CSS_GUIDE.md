# CSS guide (src/index.html)

The stylesheet is layered by *source order* in these `<style>` blocks (later wins at equal specificity):
`main` (base + components) → `#flat` (flat theme, applied when `html:not(.nx)`) → `#x3/#x4/#x2` (card/gallery/chip add-ons) → `#hx` (new home, cards, pages, forms…).

Rules of thumb
1. **Do not add `!important`.** `tests/css_lint.py` fails if the count grows (budget in `tests/css_budget.txt`). Use a more specific selector (`html body #app .thing`) or put the rule later in `#hx`.
2. The `#flat` theme forces a flat yellow look on every `button:not(.s)`. Buttons that need another look must either carry class `.s` or use a selector with higher specificity than `html:not(.nx) main button:not(.s)` **and** `!important` only for the properties that theme forces (background, color, box-shadow, filter).
3. Prefix new components with a short unique class (`cx*`, `pv*`, `dm*`…) — generic class names collide with old rules (we hit `.dt`, `--a`).
4. Use `translate="no"` for user data (names, areas) and add new UI strings to the dictionary `D` blocks (`_DX3/_DX4`) — `tests/i18n.py` checks Turkish/English.
5. Check visually: `python3 tests/visual.py dist 8000 /tmp/new` then `python3 scripts/vdiff.py /tmp/base /tmp/new` (98 deterministic snapshots).
6. `tools/impdrop.py` removes `!important` only where no snapshot changes (run it again after big style changes).

State after the 2026-11-30 pass: 296 → 247 CSS `!important` declarations. The remaining ones are load-bearing because of the theme layers (#flat/nx); removing them needs a migration to `@layer` or design tokens across the whole sheet.
