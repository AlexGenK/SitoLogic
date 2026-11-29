require "test_helper"

class MenuTest < ActiveSupport::TestCase
  test "structure sizes must be positive" do
    menu = Menu.new(code: "M2", name: "Test", days_count: 0, meals_per_day: 1, items_per_meal: 1, variants_per_item: 1)

    assert_not menu.valid?
    assert_equal [ :days_count ], menu.errors.attribute_names
  end

  test "cannot shrink structure below filled items" do
    menu = menus(:one)

    menu.days_count = 6
    assert_not menu.valid?
    assert menu.errors.added?(:days_count, :items_outside)

    menu.days_count = 8
    assert menu.valid?
  end

  test "total_amount averages variants of a dish" do
    menu = menus(:one)
    menu.menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    menu.menu_items.create!(day: 1, meal: 2, position: 1, variant: 1, food: foods(:one), amount: 50)
    assert_equal 175, menu.total_amount
    assert_equal 87.5, menu.average_daily_amount   # 2 filled days
  end

  test "filled_counts counts days, meals and dishes with foods" do
    menu = menus(:one)
    menu.menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    menu.menu_items.create!(day: 1, meal: 2, position: 1, variant: 1, food: foods(:one), amount: 50)
    assert_equal({ days: 2, meals: 2, dishes: 2 }, menu.filled_counts)
  end

  test "nutrient_totals averages variants of a dish and skips zeros" do
    menu = menus(:one)
    menu.menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    menu.menu_items.create!(day: 1, meal: 2, position: 1, variant: 1, food: foods(:one), amount: 50)
    totals = menu.nutrient_totals
    assert_in_delta 106.875, totals[nutrients(:water)]   # 85.5 × 1.5 / 2 + 85.5 × 0.5
    assert_in_delta 0.375, totals[nutrients(:protein)]
    assert_not totals.key?(nutrients(:fat))
  end

  test "food_amounts sums the cells of each food" do
    menu = menus(:one)
    menu.menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    menu.menu_items.create!(day: 1, meal: 2, position: 1, variant: 1, food: foods(:one), amount: 50)
    amounts = menu.food_amounts
    assert_equal 200, amounts[foods(:one)]   # 150 + 50
    assert_equal 100, amounts[foods(:two)]
  end

  test "weight_composition splits the daily weight and converts sugars and starch to weight" do
    menu = Menu.create!(code: "W1", name: "Weight", days_count: 1, meals_per_day: 1, items_per_meal: 1, variants_per_item: 1)
    menu.menu_items.create!(day: 1, meal: 1, position: 1, variant: 1, food: foods(:one), amount: 200)
    { "105" => 10, "120" => 5.25, "130" => 2.75 }.each do |code, amount|
      nutrient = Nutrient.create!(code:, long_name_en: code, long_name_ukr: code, med_name_ukr: code, unit: :g)
      FoodNutrient.create!(food: foods(:one), nutrient:, amount:)
    end

    parts = menu.weight_composition
    assert_equal MenusHelper::WEIGHT_CHART_COLORS.keys, parts.keys
    assert_in_delta 171, parts[:water]        # 85.5 × 2
    assert_in_delta 10, parts[:sugars]        # 10.5 ÷ 1.05
    assert_in_delta 5, parts[:starch]         # 5.5 ÷ 1.1
    assert_in_delta 5, parts[:other_carbs]    # 20 − 10 − 5
    assert_in_delta 8.4, parts[:other]        # 200 − 171 − 0.6 − 20
    assert_in_delta 200, parts.values.sum
  end

  test "weight_composition is empty for an empty menu" do
    menus(:one).menu_items.delete_all
    assert_empty menus(:one).weight_composition
  end

  test "energy_sources uses the energy factors of the split bars and falls back to NSP fibre" do
    menu = Menu.create!(code: "E1", name: "Energy", days_count: 1, meals_per_day: 1, items_per_meal: 2, variants_per_item: 1)
    menu.menu_items.create!(day: 1, meal: 1, position: 1, variant: 1, food: foods(:one), amount: 200)
    menu.menu_items.create!(day: 1, meal: 1, position: 2, variant: 1, food: foods(:two), amount: 100)
    { one: { "105" => 10, "106" => 1, "111" => 3 }, two: { "155" => 8, "111" => 3, "112" => 2 } }.each do |food, values|
      values.each do |code, amount|
        nutrient = Nutrient.find_by(code:) || Nutrient.create!(code:, long_name_en: code, long_name_ukr: code, med_name_ukr: code, unit: :g)
        FoodNutrient.create!(food: foods(food), nutrient:, amount:)
      end
    end

    energy = menu.energy_sources
    assert_equal %i[protein carbs fat alcohol fibre], energy.keys
    assert_in_delta 2.4, energy[:protein]    # 0.3 × 2 × 4
    assert_in_delta 107, energy[:carbs]      # 20 × 3.75 (105) + 8 × 4 (155)
    assert_in_delta 0, energy[:fat]
    assert_in_delta 14, energy[:alcohol]     # 2 × 7
    assert_in_delta 19.96, energy[:fibre]    # (6 × 1.33 + 2) × 2: NSP for one, AOAC for two
  end

  test "energy_sources is empty for an empty menu" do
    menus(:one).menu_items.delete_all
    assert_empty menus(:one).energy_sources
  end

  test "energy_composition splits carbohydrates and fats so groups add up to energy_sources" do
    menu = Menu.create!(code: "E2", name: "Energy", days_count: 1, meals_per_day: 1, items_per_meal: 1, variants_per_item: 1)
    menu.menu_items.create!(day: 1, meal: 1, position: 1, variant: 1, food: foods(:one), amount: 100)
    food_nutrients(:fat).update!(amount: 10)
    { "105" => 10, "120" => 4, "130" => 5, "140" => 4, "141" => 3 }.each do |code, amount|
      nutrient = Nutrient.create!(code:, long_name_en: code, long_name_ukr: code, med_name_ukr: code, unit: :g)
      FoodNutrient.create!(food: foods(:one), nutrient:, amount:)
    end

    parts = menu.energy_composition
    assert_equal MenusHelper::ENERGY_CHART_COLORS.keys, parts.keys
    assert_in_delta 15, parts[:sugars]           # 4 × 3.75
    assert_in_delta 18.75, parts[:starch]        # 5 × 3.75
    assert_in_delta 3.75, parts[:other_carbs]    # 37.5 − 15 − 18.75
    assert_in_delta 36, parts[:saturated_fat]    # 4 × 9
    assert_in_delta 27, parts[:other_fat]        # 90 − 36 − 27
    assert_in_delta menu.energy_sources.values.sum, parts.values.sum
  end

  test "energy_composition is empty for an empty menu" do
    menus(:one).menu_items.delete_all
    assert_empty menus(:one).energy_composition
  end
end
