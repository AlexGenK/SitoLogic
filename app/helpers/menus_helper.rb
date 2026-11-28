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
