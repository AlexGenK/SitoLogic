require "csv"

module MenusHelper
  # Bar colours of the weight chart: nutrient colours of the design system; water info, alcohol violet, other secondary
  WEIGHT_CHART_COLORS = {
    water: "#1098ad", protein: "#d6336c", sugars: "#1c7ed6", starch: "#1c7ed6", other_carbs: "#1c7ed6",
    mono_fat: "#e8a317", poly_fat: "#e8a317", saturated_fat: "#e8a317", trans_fat: "#e8a317", other_fat: "#e8a317",
    alcohol: "#7048e8", fibre: "#37b24d", other: "#5f6b68"
  }.freeze
  # Top of the weight chart's axis in grams: taller bars are cut and marked «(не в масштабі)»
  WEIGHT_CHART_MAX = 140
  # Step of the weight chart's grid lines in grams
  WEIGHT_CHART_STEP = 20
  # Reference energy profiles of the UK population in percent: from food only, without alcohol, and from all sources
  UK_ENERGY_PROFILES = [
    { protein: 15, carbs: 50, fat: 35 },
    { protein: 15, carbs: 47, fat: 33, alcohol: 5 }
  ].freeze
  # Colours of the energy sources: the design system's nutrient colours as a theme.css class and hex for the PDF
  ENERGY_COLORS = {
    protein: %w[bg-protein d6336c], carbs: %w[bg-carbs 1c7ed6], fat: %w[bg-fat e8a317],
    alcohol: %w[bg-alcohol 7048e8], fibre: %w[bg-fiber 37b24d]
  }.freeze
  # Slice colours of the energy chart: the group's nutrient colour for its main part, lighter or darker for the others
  ENERGY_CHART_COLORS = {
    protein: "#d6336c", sugars: "#1c7ed6", starch: "#74b3ec", other_carbs: "#b9d8f5",
    mono_fat: "#e8a317", poly_fat: "#f0c25e", saturated_fat: "#c98a0f", trans_fat: "#a86f05", other_fat: "#f6dca0",
    alcohol: "#7048e8", fibre: "#37b24d"
  }.freeze
  # Legend groups of the energy chart in Menu#energy_composition order; a group of several parts gets a header with
  # the group's share
  ENERGY_CHART_GROUPS = {
    protein: %i[protein], carbs: %i[sugars starch other_carbs],
    fat: %i[mono_fat poly_fat saturated_fat trans_fat other_fat], alcohol: %i[alcohol], fibre: %i[fibre]
  }.freeze

  def meal_dom_id(menu, day, meal)
    dom_id(menu, "meal_#{day}_#{meal}")
  end

  def meal_nutrients_dom_id(menu, day, meal)
    dom_id(menu, "meal_nutrients_#{day}_#{meal}")
  end

  # Weight and macros with at most one decimal: 150 · 0,3 · 1 250
  def grams(value)
    number_with_precision(value, precision: 1, strip_insignificant_zeros: true, delimiter: " ")
  end

  # Summed nutrient amounts, 3 significant digits: 1 120 · 14,2 · 0,452
  def nutrient_sum(value)
    number_with_precision(value, precision: 3, significant: true, strip_insignificant_zeros: true, delimiter: " ")
  end

  # Percent with at most two decimals: 100 · 12,5 · 0,04
  def percent_share(value)
    number_with_precision(value, precision: 2, strip_insignificant_zeros: true, delimiter: " ")
  end

  # Energy in kcal, whole by default: 12 257 · 1 751 · 118,4
  def kcal_amount(value, precision: 0)
    number_with_precision(value, precision:, strip_insignificant_zeros: true, delimiter: " ")
  end

  # Items counted in each set of variants 1..count: variant N of every dish, or the dish's first variant
  # when it has no variant N
  def variant_choices(items, count)
    dishes = items.group_by(&:position).sort.map(&:last)
    (1..count).map { |variant| dishes.map { |dish| dish.find { it.variant == variant } || dish.min_by(&:variant) } }
  end

  # Totals of a meal for each set of variants 1..count: variant N of every dish, or the dish's first
  # variant when it has no variant N. Each set is { totals:, item_ids:, fallback: [positions] };
  # totals are energy (kcal), macros (g) and the carbohydrates' energy carbs_kcal (kcal)
  def meal_variant_sets(items, count)
    macros = Food.macros(items.map(&:food_id).uniq)

    variant_choices(items, count).map.with_index(1) do |chosen, variant|
      {
        totals: [ *Nutrient::MACROS.keys, :carbs_kcal ].index_with { |key| chosen.sum { (macros.dig(it.food_id, key) || 0) * it.amount / 100 } },
        item_ids: chosen.map(&:id),
        fallback: chosen.reject { it.variant == variant }.map(&:position)
      }
    end
  end

  # Shares of protein, fat and carbohydrates in percent, by energy (Nutrient::ENERGY_FACTORS, carbohydrates by their
  # carbs_kcal) or by weight; empty when there is none
  def macro_split(totals, by: :energy)
    parts =
      if by == :energy
        { protein: totals[:protein] * Nutrient::ENERGY_FACTORS[:protein], fat: totals[:fat] * Nutrient::ENERGY_FACTORS[:fat],
          carbs: totals[:carbs_kcal] }
      else
        totals.slice(:protein, :fat, :carbs)
      end
    sum = parts.values.sum
    sum.zero? ? {} : parts.transform_values { (it * 100 / sum).round(1) }
  end

  # Summed nutrients of a meal for each set of variants: [[group, [[nutrient, amount, counted, total, missing]]]] in
  # Nutrient::GROUPS order, ungrouped last. counted is how many of the set's foods have a value for the
  # nutrient (an explicit zero counts), total how many foods the set has, missing the foods without a value.
  # Zero sums are skipped.
  def meal_nutrient_sets(items, count)
    rows = FoodNutrient.where(food_id: items.map(&:food_id).uniq).includes(:nutrient).group_by(&:food_id)

    variant_choices(items, count).map do |chosen|
      sums = Hash.new { |hash, nutrient| hash[nutrient] = [ 0, [] ] }
      chosen.each do |item|
        rows.fetch(item.food_id, []).each do |row|
          sum = sums[row.nutrient]
          sum[0] += row.amount * item.amount / 100
          sum[1] << item
        end
      end

      sums.reject { |_, (amount, _)| amount.zero? }
        .map { |nutrient, (amount, counted)| [ nutrient, amount, counted.size, chosen.size, (chosen - counted).map(&:food) ] }
        .then { group_nutrient_rows(it) }
    end
  end

  # Nutrients of a day with one variant set per meal: [[group, [[nutrient, [amount per meal], total]]]];
  # a meal without the nutrient has nil, nutrients with a zero total are skipped
  def day_nutrient_groups(menu, cells, variants)
    per_meal = variants.map.with_index(1) do |variant, meal|
      items = cells.values.select { it.meal == meal }
      meal_nutrient_sets(items, menu.variants_per_item)[variant - 1].flat_map(&:last).to_h { |nutrient, amount, *| [ nutrient, amount ] }
    end

    rows = per_meal.flat_map(&:keys).uniq.map { |nutrient| [ nutrient, per_meal.map { it[nutrient] }, per_meal.sum { it[nutrient] || 0 } ] }
    group_nutrient_rows(rows.reject { |_, _, total| total.zero? })
  end

  # Rows that start with a nutrient, as [[group, rows]] in Nutrient::GROUPS order (ungrouped last), by nutrient id
  def group_nutrient_rows(rows)
    rows.sort_by { |nutrient, *| nutrient.id }
      .group_by { |nutrient, *| nutrient.group }
      .sort_by { |group, _| Nutrient.groups.keys.index(group) || Nutrient.groups.size }
  end

  # The menu table: { rows: [[item, { nutrient => amount }]], nutrients: [nutrient], totals: { nutrient => amount } }.
  # A row per filled cell by day, meal, dish and variant; amounts are in the cell's portion (per 100 g × weight / 100).
  # Only nutrients that some cell has a non-zero amount of get a column, in Nutrient::GROUPS order, then by id.
  # The totals are the plain sum of the rows, every variant included.
  def menu_grid(menu)
    items = menu.menu_items.includes(:food).order(:day, :meal, :position, :variant).to_a
    rows_by_food = FoodNutrient.where(food_id: items.map(&:food_id).uniq).where.not(amount: 0)
      .includes(:nutrient).group_by(&:food_id)

    rows = items.map do |item|
      [ item, rows_by_food.fetch(item.food_id, []).to_h { [ it.nutrient, it.amount * item.amount / 100 ] } ]
    end
    nutrients = group_nutrient_rows(rows.flat_map { it.last.keys }.uniq.map { [ it ] }).flat_map { |_, group| group.map(&:first) }

    { rows:, nutrients:, totals: nutrients.index_with { |nutrient| rows.sum { it.last[nutrient] || 0 } } }
  end

  # Column header of a nutrient in the menu table: «Білки, г»
  def menu_grid_nutrient_label(nutrient)
    [ nutrient.med_name_ukr.presence || nutrient.display_name, nutrient.unit_ukr ].compact.join(", ")
  end

  # Nutrient amounts of the menu table with at most two decimals: 1 983 000 · 128,25 · 0,45
  def menu_grid_amount(value)
    number_with_precision(value, precision: 2, strip_insignificant_zeros: true, delimiter: " ")
  end

  # The menu table as CSV for Excel: «;» between fields, decimal commas without thousands delimiters,
  # UTF-8 with a BOM; the same columns and rows as the page, then the totals
  def menu_grid_csv(grid)
    number = ->(value, precision) { number_with_precision(value, precision:, strip_insignificant_zeros: true, delimiter: "") if value }
    labels = %w[day meal dish variant source code group name amount].map { t("menus.grid.#{it}") }

    "﻿" + CSV.generate(col_sep: ";") do |csv|
      csv << [ *labels, *grid[:nutrients].map { menu_grid_nutrient_label(it) } ]
      grid[:rows].each do |item, amounts|
        food = item.food
        csv << [ item.day, item.meal, item.position, item.variant, food.source_code, food.code, food.group_code,
                 food.name_ukr.presence || food.name_en, number.(item.amount, 1),
                 *grid[:nutrients].map { number.(amounts[it], 2) } ]
      end
      csv << [ t("menus.grid.total"), *Array.new(7), number.(grid[:rows].sum { it.first.amount }, 1),
               *grid[:nutrients].map { number.(grid[:totals][it], 2) } ]
    end
  end

  # Rows of the menu report as { key => value } in display order; the label of a row is t("menus.report.<key>")
  def menu_report_rows(menu)
    total = menu.total_amount
    {
      code: menu.code,
      name: menu.name,
      items_count: menu.menu_items.count.to_s,
      total_amount: t("menus.report.grams", value: grams(total)),
      daily_amount: t("menus.report.grams", value: grams(menu.average_daily_amount)),
      structure: [
        t("menus.report.days", count: menu.days_count),
        t("menus.report.meals", count: menu.meals_per_day),
        t("menus.report.dishes", count: menu.items_per_meal),
        t("menus.report.variants", count: menu.variants_per_item)
      ].join(" · ")
    }
  end

  # Nutrients of the menu report: [[group, [[nutrient, total, per_day, per_meal, per_dish]]]] in Nutrient::GROUPS
  # order; the averages are over the filled days, meals and dishes
  def menu_report_nutrient_groups(menu)
    divisors = menu.filled_counts.values_at(:days, :meals, :dishes)
    rows = menu.nutrient_totals.map { |nutrient, total| [ nutrient, total, *divisors.map { total / it } ] }
    group_nutrient_rows(rows)
  end

  # The same groups as text for the PDF: [[group label, [[name, unit, total, per_day, per_meal, per_dish]]]]
  def menu_report_nutrient_text(groups)
    groups.map do |_, rows|
      [
        rows.first.first.group_ukr || t("foods.nutrients.other_group"),
        rows.map { |nutrient, *amounts| [ nutrient.display_name, nutrient.unit_ukr.to_s, *amounts.map { nutrient_sum(it) } ] }
      ]
    end
  end

  # Foods of the menu report: [[food, grams, percent]] by percent ascending, then by name. grams is the plain sum
  # of the food's cells, percent is of total_amount (a dish counts as the mean of its variants), so the percents
  # add up to more than 100 when dishes have several variants
  def menu_report_foods(menu)
    total = menu.total_amount
    menu.food_amounts.map { |food, amount| [ food, amount, amount * 100 / total ] }
      .sort_by { |food, _, share| [ share, food.name_ukr ] }
  end

  # Energy sources of the menu report as text, or nil when the menu has no energy:
  # { per_day:, rows: [{ source:, label:, share:, cells: }], total: cells }. cells are kcal in all, per filled day,
  # per 100 g of total_amount, percent of the total and the two UK profiles ("" where a profile has no value)
  def menu_report_energy(menu)
    sources = menu.energy_sources
    total = sources.values.sum
    return if total.zero?

    days = menu.filled_counts[:days]
    weight = menu.total_amount
    cells = lambda do |kcal, uk|
      [ kcal_amount(kcal), kcal_amount(kcal / days), kcal_amount(kcal * 100 / weight, precision: 1),
        percent_share((kcal * 100 / total).round(1)), *uk.map { it ? percent_share(it) : "" } ]
    end

    {
      per_day: kcal_amount(total / days),
      rows: sources.map do |source, kcal|
        { source:, label: t("menus.report.energy_sources.#{source}"), share: (kcal * 100 / total).round(1),
          cells: cells.(kcal, UK_ENERGY_PROFILES.map { it[source] }) }
      end,
      total: cells.(total, [ 100, 100 ])
    }
  end

  # The energy chart of the menu report, or nil when the menu has no energy: { title:, basis:, footer:,
  # data: { label => percent }, colors:, legend: [{ label:, text:, color:, separate: }], slices: [{ fraction:, color: }] };
  # a legend row without a colour is a group header, separate marks a one-part group after the first (alcohol, fibre)
  # that starts with the same gap as a header. Shares are of the energy sources' total, so a group's share is its row
  # in the energy sources table
  def menu_report_energy_chart(menu)
    parts = menu.energy_composition
    total = parts.values.sum
    return if total.zero?

    counts = menu.filled_counts
    share = ->(kcal) { t("menus.report.energy_chart_share", value: percent_share((kcal * 100 / total).round(1))) }
    labels = parts.keys.index_with { t("menus.report.weight_parts.#{it}") }

    {
      title: t("menus.report.energy_chart_title"),
      basis: t("menus.report.energy_chart_basis", kcal: kcal_amount(total / counts[:days]), grams: grams(menu.average_daily_amount)),
      footer: [ t("menus.report.days", count: counts[:days]), t("menus.report.meals", count: counts[:meals]),
                t("menus.report.dishes", count: counts[:dishes]), t("menus.report.items", count: menu.menu_items.count) ].join(" · "),
      data: parts.to_h { |key, kcal| [ labels[key], (kcal * 100 / total).to_f.round(1) ] },
      colors: ENERGY_CHART_COLORS.values_at(*parts.keys),
      legend: ENERGY_CHART_GROUPS.each_with_index.flat_map do |(group, keys), index|
        rows = keys.map { { label: labels[it], text: share.(parts[it]), color: ENERGY_CHART_COLORS[it] } }
        next [ { label: t("menus.report.energy_sources.#{group}"), text: share.(keys.sum { parts[it] }) }, *rows ] if keys.many?

        rows.map { it.merge(separate: index.positive?) }
      end,
      slices: parts.map { |key, kcal| { fraction: (kcal / total).to_f, color: ENERGY_CHART_COLORS[key].delete_prefix("#") } }
    }
  end

  # Chartkick pie of menu_report_energy_chart; the legend is drawn next to it in HTML
  def menu_report_energy_pie(chart)
    pie_chart chart[:data], id: "menu_energy_chart", height: "320px", legend: false, colors: chart[:colors],
      suffix: " %", decimal: ",", round: 1, dataset: { borderColor: "#ffffff", borderWidth: 1 }
  end

  # Column chart of Menu#weight_composition: a bar per part, labelled «name · share %» of the sum
  def menu_report_weight_chart(composition)
    labels = weight_chart_labels(composition)
    data = composition.to_h { |key, grams| [ labels[key], grams.to_f.round(1) ] }
    colors = WEIGHT_CHART_COLORS.values_at(*composition.keys)

    column_chart data, id: "menu_weight_chart", height: "420px", discrete: true, max: WEIGHT_CHART_MAX,
      suffix: " г", thousands: " ", decimal: ",", round: 1, zeros: true,
      dataset: { backgroundColor: colors.map { "#{it}cc" }, borderColor: colors, borderWidth: 1, borderRadius: 3 },
      library: {
        layout: { padding: { top: 38 } },
        scales: { y: { ticks: { stepSize: WEIGHT_CHART_STEP, maxTicksLimit: 8 } }, x: { ticks: { minRotation: 45, maxRotation: 45, autoSkip: false } } },
        plugins: { valueLabels: { offScale: t("menus.report.weight_off_scale") } }
      }
  end

  # The same chart for MenuReportPdf: { title:, basis:, note:, off_scale:, max:, ticks: [[grams, text]],
  # bars: [{ label:, value:, text:, color: }] }; note is nil when no bar is cut
  def menu_report_weight_chart_pdf(composition)
    labels = weight_chart_labels(composition)
    {
      title: t("menus.report.weight_title"),
      basis: t("menus.report.weight_basis", value: grams(composition.values.sum)),
      note: (t("menus.report.weight_note", max: WEIGHT_CHART_MAX) if composition.values.any? { it > WEIGHT_CHART_MAX }),
      off_scale: t("menus.report.weight_off_scale"),
      max: WEIGHT_CHART_MAX,
      ticks: (0..WEIGHT_CHART_MAX).step(WEIGHT_CHART_STEP).map { [ it, t("menus.report.grams", value: it) ] },
      bars: composition.map do |key, amount|
        { label: labels[key], value: amount.to_f, text: grams(amount.to_f.round(1)), color: WEIGHT_CHART_COLORS[key].delete_prefix("#") }
      end
    }
  end

  # Bar labels of the weight chart: { part => "name · share %" }, the share of the sum of all parts
  def weight_chart_labels(composition)
    total = composition.values.sum
    composition.to_h do |key, amount|
      [ key, t("menus.report.weight_label", name: t("menus.report.weight_parts.#{key}"), share: percent_share((amount * 100 / total).round(1))) ]
    end
  end
end
