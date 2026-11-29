# SitoLogic design system

UI rules for SitoLogic. The interface is built from Bootstrap 5.3 primitives; the theme lives in `app/assets/stylesheets/theme.css`, which overrides Bootstrap CSS variables (Bootstrap is vendored precompiled, there is no Sass build). Follow this document for every new screen; when a rule has to change, change it here and in `theme.css` together.

## Interface language

The interface is Ukrainian only (`uk`): navigation, page titles, buttons, labels, hints, flash messages and validation errors. There is no language switch. Examples in this document use the Ukrainian wording that goes into the UI.

- Data stays bilingual: `*_en` / `*_ukr` columns are kept, and forms edit both.
- Views show `*_ukr` and fall back to `*_en` while the Ukrainian value is empty (the source database is English only).
- UI strings go through Rails I18n (`config/locales/uk.yml`), not hardcoded in views, so another language can be added later without touching templates.
- Numbers, dates and units follow Ukrainian conventions: decimal comma, `г`, `ккал`, `%`.

## Principles

- Calm, light interface: white surfaces on a light page, thin borders, almost no shadows.
- Colour carries meaning. Primary marks actions and the current location; status colours mean status; nutrient colours mean nutrients — nothing else.
- Never convey information by colour alone: status badges always have text, charts have labels or a legend.
- Use Bootstrap classes and utilities first; add a custom class to `theme.css` only when Bootstrap has nothing suitable.

## Colours

| Role | Value | Use |
|---|---|---|
| `primary` | `#0f766e` (hover `#0d635c`, active `#0b524c`) | main button, active nav item, links, focus |
| `primary-subtle` / `primary-emphasis` | `#e0f2f0` / `#0b4d47` | soft badges, selected rows, active item background |
| accent (`--sl-accent`, `.text-accent`) | `#f08c3a` | graphics only: logo, illustrations. Never text or buttons (contrast 2.5:1) |
| `secondary` | `#5f6b68` | secondary text, quiet buttons |
| `success` | `#2b7a3b` | "within norm", success messages |
| `warning` | `#e8a317`, dark text | "below norm", warnings |
| `danger` | `#c92a2a` | errors, deletion, "above norm" |
| `info` | `#1098ad`, dark text | rare informational notes |
| page background (`--sl-page-bg`) | `#f7f8f6` | `body` only |
| surfaces (`--bs-body-bg`) | `#ffffff` | cards, inputs, modals, navbar |
| text (`--bs-body-color`) | `#1f2a28` | body text |
| borders | `#e2e6e3`; inputs `#cdd4d0` | |

Primary is teal rather than green on purpose, so that actions are not confused with the "within norm" status.

### Nutrient colours

Fixed for charts, progress bars and markers. Text next to them keeps the normal colour.

| Nutrient | UI label | Colour | Classes |
|---|---|---|---|
| Protein | Білки | `#d6336c` | `.bg-protein`, `.text-protein` |
| Fat | Жири | `#e8a317` | `.bg-fat`, `.text-fat` |
| Carbohydrates | Вуглеводи | `#1c7ed6` | `.bg-carbs`, `.text-carbs` |
| Fibre | Клітковина | `#37b24d` | `.bg-fiber`, `.text-fiber` |
| Alcohol | Алкоголь | `#7048e8` | `.bg-alcohol` |
| Energy | Енергія, ккал | `primary` or neutral | |

Macronutrient split bars come in pairs, each with a label line above it: the energy share
(protein 4 and fat 9 kcal per gram, carbohydrates 3.75 for available carbohydrate `105` or 4 for `155` / `156`,
`Nutrient::ENERGY_FACTORS` / `CARB_ENERGY_FACTORS`; «Частка енергії: Б 19 % · Ж 41 % · В 40 %») and the weight share
(«Частка маси: Б 25 % · Ж 24 % · В 52 %»). Shares are rounded to whole percent. Markup of one bar:

```erb
<div class="progress-stacked" style="height: .5rem">
  <div class="progress" role="progressbar" aria-label="Білки" style="width: 14%"><div class="progress-bar bg-protein"></div></div>
  <div class="progress" role="progressbar" aria-label="Жири" style="width: 16%"><div class="progress-bar bg-fat"></div></div>
  <div class="progress" role="progressbar" aria-label="Вуглеводи" style="width: 70%"><div class="progress-bar bg-carbs"></div></div>
</div>
```

### Norm status

Always a soft badge with text:

| Status | UI label | Classes |
|---|---|---|
| Below norm | Нижче норми | `badge bg-warning-subtle text-warning-emphasis` |
| Within norm | У нормі | `badge bg-success-subtle text-success-emphasis` |
| Above norm | Перевищення | `badge bg-danger-subtle text-danger-emphasis` |

## Logo

A balance ring: a primary ring with one accent segment (a balanced plate / nutrient split) and a primary leaf in the centre.

- Files: `public/icon.svg` (favicon, adapts to dark browser UI), `public/icon.png` (512 px, white background, for `apple-touch-icon` and PWA), `app/views/application/_logo.html.erb` (inline SVG for the UI, sized by `.app-logo`).
- Colours are fixed: primary `#0f766e`, accent `#f08c3a`; on dark backgrounds the primary becomes `#2db5a8`. Do not recolour, outline or add shadows.
- Minimum size 16 px. Keep clear space of at least a quarter of the logo width around it.
- The wordmark «SitoLogic» is set in the UI font, semibold, primary colour, to the right of the ring.

## Typography and shape

- Bootstrap system font stack (covers Cyrillic). Base size 1rem.
- Headings are semibold (600). No `display-*` classes on working screens.
- Numbers in tables and summaries: `.num` (tabular figures, right-aligned, no wrapping). Units go in the column header («Білки, г», «ккал»), not in each cell. Decimal separator is a comma. Exception: report tables (below).
- Reference codes (source, group type, group code): `.code`, or a soft badge `badge bg-primary-subtle text-primary-emphasis`.
- Radius: `.5rem` controls, `.75rem` cards and modals, `rounded-pill` badges.
- Shadows: none on cards (border only); dropdowns and modals keep Bootstrap's.
- Icons: Bootstrap Icons, always together with text. Icon-only buttons are allowed only in table rows and in the ‹ › arrows of a switcher, and must have `title` and `aria-label`.

## Layout and navigation

- Top navbar: `navbar navbar-expand-lg app-navbar sticky-top`, white with a bottom border.
  - Left: brand — `render "logo"` + «SitoLogic» in primary.
  - Main sections, at most five: Меню · Раціони · Продукти · Довідники ▾ (Джерела, Групи, Нутрієнти).
  - The active link gets `.active` and `aria-current="page"`; it is shown in primary with a 2px underline.
  - Right (`ms-auto`): «Налаштування» with `bi-gear`; it is not one of the main sections.
  - Right: the user menu. No language switch while the interface is Ukrainian only.
- Sections with sub-pages (References) use a left column `col-lg-3` with `nav nav-pills flex-column` or `list-group`, not a second navbar.
- Breadcrumbs only deeper than two levels (Продукти → Група → Продукт).
- Page content: `container-xl py-4`; page header is an `h1.h3` with the main action aligned right.

## Buttons

| Kind | Class | When |
|---|---|---|
| Main | `btn btn-primary` | one per screen or block: «Зберегти», «Додати страву» |
| Secondary | `btn btn-outline-secondary` | «Скасувати», «Назад», «Експорт» |
| Destructive on a page | `btn btn-outline-danger` | «Видалити» — opens a confirmation |
| Destructive confirmation | `btn btn-danger` | only inside the confirmation modal |
| Text | `btn btn-link` | «Детальніше», «Показати всі» |
| Table row | add `btn-sm` | edit / delete a row |

- Labels are a verb + object («Додати продукт»), never «ОК» or «Надіслати».
- Order: secondary on the left, main on the right; groups aligned right (`d-flex justify-content-end gap-2`).
- Submit buttons use `data-turbo-submits-with` («Збереження…») instead of custom spinners.

## Forms

- Label above the field (`form-label`); placeholders never replace labels. Required fields: `<span class="required-mark">*</span>` after the label.
- Translatable fields (`*_en` / `*_ukr`) sit side by side in one row, the data language in a muted suffix of the label (the marker refers to the data, not to the interface):

  ```erb
  <div class="row g-3">
    <div class="col-md-6">
      <%= f.label :name_en, class: "form-label" do %>Назва <span class="text-body-secondary fw-normal">EN</span><% end %>
      <%= f.text_field :name_en, class: "form-control" %>
    </div>
    <div class="col-md-6">
      <%= f.label :name_ukr, class: "form-label" do %>Назва <span class="text-body-secondary fw-normal">UK</span><% end %>
      <%= f.text_field :name_ukr, class: "form-control" %>
    </div>
  </div>
  ```

- Numeric fields with units: `input-group` with `input-group-text` («г», «ккал», «%»).
- Validation: `is-invalid` on the field and `invalid-feedback` under it. An `alert alert-danger` summary at the top only when there are more than two errors.
- Width: forms are not full width — `col-lg-8` / `col-xl-6`. Long forms are split into cards with section headings.
- Long checkbox lists (default sources in the settings): `.check-columns` — two columns from `md` split by a vertical rule, items read top to bottom; a reference item shows its code in a soft badge before the name and its count muted on the right.
- Actions at the bottom, separated by a top border (`border-top pt-3 mt-4`), per the button rules.

## Modals

- Used for confirmations and quick actions (picking a food for a dish, editing a portion). Long editing goes to a separate page.
- `modal-dialog-centered`; default size for confirmations, `modal-lg modal-dialog-scrollable` for pickers with search,
  `modal-xl` for a picker with a detail panel of the chosen item on the right (the menu food picker shows the food's
  nutrients per 100 g there). The content sets the size with `data-modal-size` on its root; `lg` when it is absent.
- White header with a question as the title («Видалити страву?»), the body says exactly what will happen, footer buttons follow the button rules.
- Content is loaded through a Turbo Frame and opened by a Stimulus controller; modals are not duplicated in every page's markup.

## Tables, cards, feedback

- Tables: `table table-hover align-middle` inside `table-responsive`. The header is tinted by the theme. Totals row is `fw-semibold`. Long lists: sticky header and pagination below; search and filters in a row above the table.
- Report tables («показник — значення», a menu report): `table align-middle mb-0 report-table` in a full-width card with the title in the card header. Labels in `th scope="row"` (muted, 30% of the width), values left-aligned with tabular figures; the unit goes in the value («125 г»), since each row has its own unit.
  A «Завантажити PDF» button (`btn btn-outline-secondary btn-sm`, `bi-file-earmark-pdf`, `data-turbo="false"`) sits at the right of the card header. The PDF repeats the same rows (A4, DejaVu Sans, muted labels in 40% of the width).
  Below the overview, a «Аналіз нутрієнтів» card holds the menu's nutrient table, grouped like the day table (`table table-sm table-hover`, `tr.nutrient-group-header`): Нутрієнт, Одиниця, Усього (semibold), На день, На прийом їжі, На страву. A dish counts as the mean of its variants; the averages are over the filled days, meals and dishes. The PDF repeats it after the overview with the header row on every page.
  Then a «Вміст поживних речовин за вагою» card: a Chartkick column chart (420px) of what the mean daily weight is made of — water first, then protein, sugars, starch, unidentified carbohydrates, the four fat fractions, unidentified fats, alcohol, fibre, other. Bars use the nutrient colours (carbohydrates blue, fats yellow), water `info`, alcohol `#7048e8`, other `secondary`; each is labelled «назва · частка %» and carries its value above it. The y axis stops at 140 g; a taller bar is cut and its value gets a muted second line «(не в масштабі)», with a note under the chart. The basis «г на день · разом N г» sits at the right of the header. The PDF draws the same chart with Prawn
(vector, before the foods table): grid every 20 g, bars at 80 % opacity, labels rotated 45°, the note only when a bar is cut.
  Then a «Джерела енергії» card: a stacked split bar (`progress-stacked`, nutrient colours) over a `table table-sm table-hover` — Енергія з (a colour square `.energy-swatch` before the name), Усього, ккал, На день, На 100 г, Частка, %, and the UK reference profiles «UK, їжа, %» / «UK, усього, %» in muted text; a `fw-semibold` «Разом» row in `tfoot` and the UK note in the card footer. All five sources are shown, zeros included. Energy is protein, fat and carbohydrates as in the split bars, alcohol × 7 and fibre × 2 kcal/g (AOAC fibre, or NSP × 1.33 without it). «N ккал на день» sits at the right of the header. The PDF repeats it before the foods table.
  Then a «Внесок нутрієнтів в енергію» card, only when the menu has energy: a Chartkick pie (320px, `col-md-7`) of the energy sources split further — protein, sugars, starch, unidentified carbohydrates, mono-, poly-unsaturated, saturated and trans fats, unidentified fats, alcohol, fibre — with a grouped legend on the right (`col-md-5`): a colour square, the name and the share; the carbohydrate and fat groups get a muted semibold header with the group's share; headers, alcohol and fibre start with `pt-3`, so every nutrient group stands apart. Slices use the group's nutrient colour, lighter or darker for its fractions. Sugars and starch count at 3.75 kcal/g, fat fractions at 9; the unidentified parts are the rest of their group, so every group matches its row in «Джерела енергії». «N ккал на день · з N г продуктів» sits at the right of the header; the footer gives days · meals · dishes · foods. The PDF draws the same pie with Prawn after the energy table.
  Last, a «Продукти меню» card: one row per food (Джерело, Код as `.code`, «Вага, г», «Частка, %», Назва linked to the food), by share ascending, with a `fw-semibold` «Разом» row in `tfoot`. A food's weight is the plain sum of its cells, every variant included; its share is of the overview's total (a dish counts as the mean of its variants), so the shares add up to more than 100 when dishes have several variants. «Разом» shows the overview's total and 100. The PDF repeats it last.
- Multi-value filters: a `dropdown` with checkboxes in the filter row (`data-bs-auto-close="outside"`), the number of selected values in a soft badge on the button, applied by the form's submit button. A filter with default values (from the settings) always sends an empty value too, so unchecking everything means «all», not «defaults».
- Grouped reference lists (a food's nutrients): a card at most 800px tall (`.nutrient-card`). The group nav (`nav nav-pills flex-column` in a `col-lg-3` column, hidden below `lg`) stays in place; the table scrolls inside its own column with a sticky header and one tinted group row (`tr.nutrient-group-header`) per group. The `scrollspy` Stimulus controller highlights the group at the top of the table and scrolls the table, not the page, to a clicked group. The basis («Вміст на 100 г продукту») is stated in the card header. Zero amounts are never shown.
- Menu navigation: the days are `nav nav-pills` («День N»); the whole-menu views («Звіт» `bi-bar-chart`,
  «Таблиця» `bi-table`) sit in the same list at the right (`ms-auto`), after a vertical rule
  (`li.vr.mx-2`, `aria-hidden`), always with their icons, so they don't read as more days.
- Menu table («Таблиця»): a card «Продукти й нутрієнти меню» with the basis «Вміст у порції продукту» at the right of
  the header. `table table-sm table-hover` with vertical rules (`.menu-grid`): a row per filled cell by day, meal, dish
  and variant — День, Прийом, Страва, Варіант, Джерело, Код (linked to the food), Група, Назва (in full, wraps, at least
  15rem), «Вага, г» (a stronger rule after it) — then a column per
  nutrient that some cell has, «Назва, од.» with the full name in `title`, not split into groups. Amounts are in the
  cell's portion, with at most two decimals (`menu_grid_amount`); an empty cell means none. A `fw-semibold` «Разом» row in `tfoot` is the plain sum of all rows,
  every variant included. The table scrolls in its own pane (75vh) with a sticky header and totals; no column is fixed.
  A «Завантажити CSV» button (`btn btn-outline-secondary btn-sm`, `bi-filetype-csv`, `data-turbo="false"`) sits at the
  right of the header when the menu has foods. The CSV is for Excel: «;» between fields, decimal commas without
  thousands delimiters, UTF-8 with a BOM; the same columns and rows, then «Разом».
- Menus and diets are cards: day → meals → dishes. A menu day shows the meal cards in one column (`col-lg-8`) and,
  on the right (`col-lg-4`, sticky under the navbar), the summed nutrients of the chosen meal for the variant set its
  card shows; «Нутрієнти ›» in a card header chooses the meal, the chosen card has a primary border. A sum that only
  part of the foods have a value for carries a soft warning badge «2/3».
  Below the cards, full width, the day table: a column per meal for the set its card shows, «Разом» in semibold
  and a unit column without a header; Rails renders it into a lazy Turbo Frame and re-renders it when a card's set
  or foods change. The day table has no «2/3» badges. A meal card ends with the totals and the pair of macronutrient split bars. When dishes have several variants, ‹ › arrows switch the totals between variant sets («Варіант 2 з 3»): variant N of every dish, or its first variant when it has none; the counted foods are outlined in primary. A dish's variants stay on one line; when they don't fit, the strip scrolls sideways.
- Flash messages: success as a toast in the top-right corner, hidden after 4 s; errors as an inline `alert` that stays.
- Empty states: one short sentence and the main button («Меню ще немає» → «Створити меню»).

## Dark theme

Not supported yet. All colours are CSS variables, so it can be added later as a `[data-bs-theme=dark]` block in `theme.css`.
