require "test_helper"

class MenusHelperTest < ActionView::TestCase
  test "menu_report_weight_chart_pdf gives a bar per part with label, value and colour" do
    chart = menu_report_weight_chart_pdf({ water: 150, protein: 50 })
    assert_equal "Вміст поживних речовин за вагою", chart[:title]
    assert_equal "г на день · разом 200 г", chart[:basis]
    assert_equal [ "Вода · 75 %", "Білки · 25 %" ], chart[:bars].pluck(:label)
    assert_equal [ "1098ad", "d6336c" ], chart[:bars].pluck(:color)
    assert_equal [ 0, "0 г" ], chart[:ticks].first
    assert_equal [ 140, "140 г" ], chart[:ticks].last
    assert_equal "Стовпчики вище 140 г обрізано, їхня висота не в масштабі.", chart[:note]
  end

  test "menu_report_weight_chart_pdf has no note when no bar is cut" do
    assert_nil menu_report_weight_chart_pdf({ protein: 50 })[:note]
  end

  test "macro_split takes the carbohydrates' energy from carbs_kcal" do
    totals = { protein: 10.0, fat: 10.0, carbs: 20.0, carbs_kcal: 75.0 }
    assert_equal({ protein: 19.5, fat: 43.9, carbs: 36.6 }, macro_split(totals))
    assert_equal({ protein: 25.0, fat: 25.0, carbs: 50.0 }, macro_split(totals, by: :weight))
  end

  test "menu_report_energy formats energy per day, per 100 g and shares with UK profiles" do
    energy = menu_report_energy(menus(:one))
    assert_equal "2", energy[:per_day]
    protein = energy[:rows].first
    assert_equal [ "Білки", 100.0 ], [ protein[:label], protein[:share] ]
    assert_equal [ "2", "2", "1,2", "100", "15", "15" ], protein[:cells]
    assert_equal [ "", "5" ], energy[:rows].find { it[:source] == :alcohol }[:cells].last(2)
    assert_equal [ "2", "2", "1,2", "100", "100", "100" ], energy[:total]
  end

  test "menu_report_energy is nil without energy" do
    menus(:one).menu_items.delete_all
    assert_nil menu_report_energy(menus(:one))
  end
end
