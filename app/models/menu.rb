class Menu < ApplicationRecord
  STRUCTURE = {
    days_count: :day,
    meals_per_day: :meal,
    items_per_meal: :position,
    variants_per_item: :variant
  }.freeze
  # Codes of the nutrients Menu#weight_composition is built from
  WEIGHT_NUTRIENTS = {
    water: "101", protein: "103", fat: "104", carbs: "105", sugars: "120", starch: "130", mono_fat: "141",
    poly_fat: "142", saturated_fat: "140", trans_fat: "143", alcohol: "106", fibre: "111"
  }.freeze
  # Codes of alcohol and fibre for Menu#energy_sources: fibre is AOAC fibre, or Englyst NSP × NSP_TO_AOAC for a food
  # without an AOAC value
  ALCOHOL = "106"
  FIBRE_AOAC = "112"
  FIBRE_NSP = "111"
  NSP_TO_AOAC = 1.33

  has_many :menu_items, dependent: :destroy

  validates :code, presence: true, uniqueness: true
  validates :name, presence: true
  validates(*STRUCTURE.keys, numericality: { only_integer: true, greater_than: 0 })
  validate :structure_fits_items, on: :update

  # Filled cells of a day keyed by [meal, position, variant]
  def cells(day)
    menu_items.where(day:).includes(:food).index_by { [ it.meal, it.position, it.variant ] }
  end

  # Weight of the menu in grams: a dish with several variants counts as the mean of its variants
  def total_amount
    menu_items.group(:day, :meal, :position).average(:amount).values.sum(0)
  end

  # Mean weight per filled day (a day with at least one food)
  def average_daily_amount
    days = filled_counts[:days]
    days.zero? ? 0 : total_amount / days
  end

  # Numbers of filled days, meals and dishes: the divisors of the report's averages
  def filled_counts
    dishes = menu_items.distinct.pluck(:day, :meal, :position)
    { days: dishes.map(&:first).uniq.size, meals: dishes.map { it.first(2) }.uniq.size, dishes: dishes.size }
  end

  # Nutrients of the whole menu as { nutrient => amount }: a dish counts as the mean of its variants, a variant
  # without the nutrient counts as zero. Zero totals are skipped.
  def nutrient_totals
    items = menu_items.to_a
    variants = dish_variant_counts(items)
    rows = FoodNutrient.where(food_id: items.map(&:food_id).uniq).includes(:nutrient).group_by(&:food_id)

    totals = Hash.new(0)
    items.each do |item|
      share = item.amount / 100 / variants[[ item.day, item.meal, item.position ]]
      rows.fetch(item.food_id, []).each { |row| totals[row.nutrient] += row.amount * share }
    end
    totals.reject { |_, amount| amount.zero? }
  end

  # Weight of each food in the menu as { food => grams }: the plain sum of its cells, every variant included
  def food_amounts
    amounts = menu_items.group(:food_id).sum(:amount)
    Food.where(id: amounts.keys).index_with { amounts[it.id] }
  end

  # What the mean daily weight is made of, as { part => grams } in chart order. Sugars and starch are converted from
  # monosaccharide equivalents to weight (÷ 1.05, ÷ 1.1); unidentified carbohydrates and fats are the rest of available
  # carbohydrates (105) and fat (104); other is the rest of the weight. Negative rests count as zero. Empty for an empty menu.
  def weight_composition
    days = filled_counts[:days]
    return {} if days.zero?

    totals = nutrient_totals.to_h { |nutrient, amount| [ nutrient.code, amount / days ] }
    amounts = WEIGHT_NUTRIENTS.transform_values { totals.fetch(it, 0) }
    sugars = amounts[:sugars] / 1.05
    starch = amounts[:starch] / 1.1
    fats = amounts.values_at(:mono_fat, :poly_fat, :saturated_fat, :trans_fat)

    parts = {
      water: amounts[:water], protein: amounts[:protein], sugars:, starch:,
      other_carbs: [ amounts[:carbs] - sugars - starch, 0 ].max,
      **amounts.slice(:mono_fat, :poly_fat, :saturated_fat, :trans_fat),
      other_fat: [ amounts[:fat] - fats.sum, 0 ].max,
      **amounts.slice(:alcohol, :fibre)
    }
    parts.merge(other: [ total_amount / days - parts.values.sum, 0 ].max)
  end

  # Energy of the whole menu in kcal as { protein:, carbs:, fat:, alcohol:, fibre: } by Nutrient::ENERGY_FACTORS and
  # Food.macros' carbs_kcal: a dish counts as the mean of its variants, a missing value counts as zero.
  # Empty for an empty menu.
  def energy_sources
    items = menu_items.to_a
    return {} if items.empty?

    ids = items.map(&:food_id).uniq
    macros = Food.macros(ids)
    others = FoodNutrient.joins(:nutrient).where(food_id: ids, nutrients: { code: [ ALCOHOL, FIBRE_AOAC, FIBRE_NSP ] })
      .pluck(:food_id, "nutrients.code", :amount)
      .group_by(&:first).transform_values { |rows| rows.to_h { |_, code, amount| [ code, amount ] } }
    factors = Nutrient::ENERGY_FACTORS
    variants = dish_variant_counts(items)

    energy = Hash.new(0)
    items.each do |item|
      share = item.amount / 100 / variants[[ item.day, item.meal, item.position ]]
      food = macros[item.food_id]
      other = others.fetch(item.food_id, {})
      energy[:protein] += (food[:protein] || 0) * factors[:protein] * share
      energy[:carbs] += (food[:carbs_kcal] || 0) * share
      energy[:fat] += (food[:fat] || 0) * factors[:fat] * share
      energy[:alcohol] += other.fetch(ALCOHOL, 0) * factors[:alcohol] * share
      energy[:fibre] += (other[FIBRE_AOAC] || other.fetch(FIBRE_NSP, 0) * NSP_TO_AOAC) * factors[:fibre] * share
    end
    energy.to_h
  end

  # What the menu's energy (Menu#energy_sources) is made of, as { part => kcal } in chart order: sugars and starch at
  # the 105 carbohydrate factor (they are monosaccharide equivalents too), the four fat fractions at the fat factor;
  # unidentified carbohydrates and fats are the rest of their source, so each group adds up to its energy_sources
  # row (a negative rest counts as zero). Empty for an empty menu.
  def energy_composition
    sources = energy_sources
    return {} if sources.empty?

    totals = nutrient_totals.to_h { |nutrient, amount| [ nutrient.code, amount ] }
    kcal = ->(part, factor) { totals.fetch(WEIGHT_NUTRIENTS[part], 0) * factor }
    carbs = %i[sugars starch].index_with { kcal.(it, Nutrient::CARB_ENERGY_FACTORS["105"]) }
    fats = %i[mono_fat poly_fat saturated_fat trans_fat].index_with { kcal.(it, Nutrient::ENERGY_FACTORS[:fat]) }

    {
      protein: sources[:protein], **carbs, other_carbs: [ sources[:carbs] - carbs.values.sum, 0 ].max,
      **fats, other_fat: [ sources[:fat] - fats.values.sum, 0 ].max,
      alcohol: sources[:alcohol], fibre: sources[:fibre]
    }
  end

  private
    # Number of variants of each dish: { [day, meal, position] => count }
    def dish_variant_counts(items)
      items.group_by { [ it.day, it.meal, it.position ] }.transform_values(&:size)
    end

    # Не дає зменшити сітку, якщо заповнені клітинки опиняться за її межами.
    def structure_fits_items
      STRUCTURE.each do |attribute, column|
        max = public_send(attribute)
        next unless max.is_a?(Integer) && will_save_change_to_attribute?(attribute)

        if menu_items.where(column => (max + 1)..).exists?
          errors.add(attribute, :items_outside)
        end
      end
    end
end
