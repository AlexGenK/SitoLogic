require "test_helper"

class MenusControllerTest < ActionDispatch::IntegrationTest
  test "index lists menus and marks the menus nav link active" do
    get menus_path
    assert_response :success
    assert_select "nav.app-navbar a.nav-link.active[href=?]", menus_path, text: "Меню"
    assert_select "tbody td a[href=?]", menu_path(menus(:one)), text: "Тижневе меню"
  end

  test "index shows empty state" do
    MenuItem.delete_all
    Menu.delete_all
    get menus_path
    assert_select "p", "Меню ще немає."
    assert_select "a.btn-primary[href=?]", new_menu_path, text: "Створити меню"
  end

  test "show renders day pills and a card per meal with dish slots" do
    get menu_path(menus(:one), day: 7)
    assert_response :success
    assert_select ".nav-pills .nav-link", text: /\AДень \d+\z/, count: 7
    assert_select ".nav-pills .nav-link.active", "День 7"
    assert_select ".card-header h2", 4
    assert_select "#meal_7_1_menu_#{menus(:one).id} .list-group-item", 3
    assert_select "a[data-turbo-frame=modal][href=?]", edit_menu_menu_item_path(menus(:one), menu_items(:one)), text: /Яблуко · 150 г/
    assert_select "a[href=?]", new_menu_menu_item_path(menus(:one), day: 7, meal: 1, position: 1, variant: 2), text: /Додати варіант/
  end

  test "show clamps day to the menu" do
    get menu_path(menus(:one), day: 99)
    assert_select ".nav-pills .nav-link.active", "День 7"
  end

  test "show sums first variants of a meal" do
    get menu_path(menus(:one), day: 7)
    assert_select ".card-footer", /0 ккал · Б 0,5 · Ж 0 · В 0 г/
    assert_select ".card-footer", /Частка енергії: Б 100 % · Ж 0 % · В 0 %/
    assert_select ".card-footer", /Частка маси: Б 100 % · Ж 0 % · В 0 %/
    assert_select ".card-footer [data-meal-variants-target=set]:not([hidden]) .progress-stacked", 2
  end

  test "show switches meal totals between variant sets" do
    get menu_path(menus(:one), day: 7)
    card = "#meal_7_1_menu_#{menus(:one).id}"
    assert_select "#{card}[data-controller=meal-variants]"
    assert_select "#{card} [data-meal-variants-target=label]", "Варіант 1 з 2"
    assert_select "#{card} [data-meal-variants-target=set]", 2
    assert_select "#{card} [data-meal-variants-target=set][hidden]", 1
    assert_select "#{card} [data-meal-variants-target=set][hidden] .form-text",
      "Без варіанта 2 (страви 1) враховано перший варіант."
    assert_select "#{card} a.menu-variant-chosen[data-item-id=?]", menu_items(:one).id.to_s
  end

  test "show counts the second variant where it exists" do
    second = menus(:one).menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    get menu_path(menus(:one), day: 7)
    assert_select "[data-meal-variants-target=set][hidden][data-items=?]", [ second.id ].to_json
  end

  test "show has no variant switcher for a menu with one variant per dish" do
    menu = Menu.create!(code: "M3", name: "Одноваріантне", days_count: 1, meals_per_day: 1, items_per_meal: 1, variants_per_item: 1)
    menu.menu_items.create!(day: 1, meal: 1, position: 1, variant: 1, food: foods(:one), amount: 100)
    get menu_path(menu)
    assert_select "[data-controller=meal-variants]", 0
    assert_select ".card-footer", /Частка маси/
  end

  test "create saves a menu and opens it" do
    assert_difference "Menu.count" do
      post menus_path, params: { menu: { code: "M2", name: "Нове", days_count: 3, meals_per_day: 3, items_per_meal: 2, variants_per_item: 1 } }
    end
    assert_redirected_to menu_path(Menu.find_by!(code: "M2"))
  end

  test "create shows errors" do
    post menus_path, params: { menu: { code: "M1", name: "", days_count: 0, meals_per_day: 1, items_per_meal: 1, variants_per_item: 1 } }
    assert_response :unprocessable_content
    assert_select "input.is-invalid[name='menu[code]'] + .invalid-feedback", "Меню з таким кодом уже є."
    assert_select "input.is-invalid[name='menu[days_count]']"
  end

  test "update refuses to shrink below filled cells" do
    patch menu_path(menus(:one)), params: { menu: { days_count: 6 } }
    assert_response :unprocessable_content
    assert_select ".invalid-feedback", "У меню є страви в днях за межами нової кількості."
    assert_equal 7, menus(:one).reload.days_count
  end

  test "show lays meals in one column with a nutrient panel per meal" do
    get menu_path(menus(:one), day: 7)
    assert_select "[data-controller=meal-nutrients] .col-lg-8 .card", 4
    assert_select "section[data-meal-nutrients-target=panel]", 4
    assert_select "section[data-meal-nutrients-target=panel][hidden]", 3
    assert_select ".card.menu-meal-selected[data-meal='1'] button.menu-nutrients-toggle", /Нутрієнти/
  end

  test "show sums nutrients of a meal per variant set" do
    get menu_path(menus(:one), day: 7)
    panel = "#meal_nutrients_7_1_menu_#{menus(:one).id}"
    assert_select "#{panel} [data-variant]", 2
    assert_select "#{panel} [data-variant='0']", /Варіант 1 з 2 · 4 показники/
    assert_select "#{panel} [data-variant='0'] td", "Вода"
    assert_select "#{panel} [data-variant='0'] td.num", /128 г/
    assert_select "#{panel} [data-variant='0'] td.num", /1 980 000 мкг/
    assert_select "#{panel} td", { text: "Жири", count: 0 }
  end

  test "show marks sums that only part of the foods have" do
    menus(:one).menu_items.create!(day: 7, meal: 1, position: 2, variant: 1, food: foods(:two), amount: 100)
    get menu_path(menus(:one), day: 7)
    assert_select "#meal_nutrients_7_1_menu_#{menus(:one).id} [data-variant='0'] .badge", "1/2"
    badge = css_select("#meal_nutrients_7_1_menu_#{menus(:one).id} [data-variant='0'] .badge").first
    assert_equal "Немає даних:\nБанан (UKN 09040)", badge["title"]
    assert_select "#meal_nutrients_7_1_menu_#{menus(:one).id} [data-variant='0'] .form-text", /сума може бути заниженою/
  end

  test "show loads the day table lazily" do
    get menu_path(menus(:one), day: 7)
    assert_select "turbo-frame#day_nutrients[loading=lazy][src=?][data-meal-nutrients-target=dayFrame]",
      menu_day_nutrients_path(menus(:one), 7)
  end

  test "show says when a meal has no foods" do
    get menu_path(menus(:one), day: 7)
    assert_select "#meal_nutrients_7_2_menu_#{menus(:one).id} p", "У цьому прийомі їжі ще немає продуктів."
  end

  test "report shows the menu overview" do
    menus(:one).menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    get report_menu_path(menus(:one))
    assert_response :success
    assert_select ".nav-pills .nav-link.active", "Звіт"
    assert_select ".card-header h2", "Аналітичний огляд меню"
    assert_select ".card-header a.btn[href=?]", report_menu_path(menus(:one), format: :pdf), text: /Завантажити PDF/
    assert_select ".report-table td.code", "M1"
    assert_select ".report-table td", "2"
    assert_select ".report-table td", "125 г"
    assert_select ".report-table td", text: "125 г", count: 2   # total and per filled day
    assert_select ".report-table td", /7 днів · 4 прийоми їжі · 3 страви · 2 варіанти/
  end

  test "report shows menu nutrients averaged over filled cells" do
    menus(:one).menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    get report_menu_path(menus(:one))
    assert_select ".card-header h2", "Аналіз нутрієнтів"
    assert_select "tr.nutrient-group-header th", "Основні показники"
    assert_select "tr", text: /Вода\s+г\s+64,1\s+64,1\s+64,1\s+64,1/
    assert_select "table:not(#menu_energy):not(#menu_foods) td", text: "Жири", count: 0
  end

  test "report shows the weight chart before the foods" do
    get report_menu_path(menus(:one))
    assert_select ".card-header h2", "Вміст поживних речовин за вагою"
    assert_select "#menu_weight_chart"
    assert_select ".card-header h2" do |titles|
      assert_equal "Продукти меню", titles.map(&:text).last
    end
  end

  test "report says when the menu has no nutrient data" do
    menus(:one).menu_items.delete_all
    get report_menu_path(menus(:one))
    assert_select ".card-body p", "Даних про нутрієнти в меню немає."
  end

  test "report lists real food weights with shares of the variant-averaged total" do
    menus(:one).menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    get report_menu_path(menus(:one))
    assert_select ".card-header h2", "Продукти меню"
    assert_equal %w[Банан Яблуко], css_select("#menu_foods tbody tr td:last-child").map { it.text.strip }
    assert_select "#menu_foods tbody tr:first-child td", text: "100"   # Банан, g
    assert_select "#menu_foods tbody tr:first-child td", text: "80"    # Банан, %
    assert_select "#menu_foods tbody tr:last-child td", text: "150"    # Яблуко, g
    assert_select "#menu_foods tbody tr:last-child td", text: "120"    # Яблуко, %
    assert_select "#menu_foods tfoot td.num", text: "125"
    assert_select "#menu_foods tfoot td.num", text: "100"
  end

  test "report says when the menu has no foods" do
    menus(:one).menu_items.delete_all
    get report_menu_path(menus(:one))
    assert_select ".card-body p", "У меню ще немає продуктів."
  end

  test "report shows energy sources and their chart right before the foods" do
    get report_menu_path(menus(:one))
    assert_select "#menu_energy tbody tr", 5
    assert_select "#menu_energy tbody tr:first-child td", text: "Білки"
    assert_select "#menu_energy tfoot th", "Разом"
    assert_select "#menu_energy_chart"
    assert_select "#menu_energy_legend li", 13   # 11 parts and 2 group headers
    assert_select "#menu_energy_legend li.pt-3", 4   # 2 group headers, alcohol and fibre
    assert_select ".card-header h2" do |titles|
      assert_equal [ "Джерела енергії", "Внесок нутрієнтів в енергію", "Продукти меню" ], titles.map(&:text).last(3)
    end
  end

  test "report says when the menu has no energy" do
    menus(:one).menu_items.delete_all
    get report_menu_path(menus(:one))
    assert_select ".card-body p", "Даних про енергію в меню немає."
    assert_select "#menu_energy_chart", 0
  end

  test "report downloads as a PDF" do
    get report_menu_path(menus(:one), format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
    assert_includes response.headers["Content-Disposition"], 'attachment; filename="menu-M1-report.pdf"'
  end

  test "grid lists a row per cell with nutrients in the portion and a totals row" do
    menus(:one).menu_items.create!(day: 7, meal: 1, position: 1, variant: 2, food: foods(:two), amount: 100)
    get grid_menu_path(menus(:one))
    assert_response :success
    assert_select ".nav-pills .nav-link.active", /Таблиця/
    assert_select "#menu_grid thead th", 13   # 9 fixed columns and water, protein, retinol, sialic acid; fat is zero
    assert_select "#menu_grid thead th", { text: "Жири, г", count: 0 }
    assert_select "#menu_grid thead th[title=?]", "N-ацетилнейрамінова кислота", text: "Сіалова кислота, г"
    assert_select "#menu_grid tbody tr", 2
    assert_select "#menu_grid tbody tr:first-child td", text: "128,25"      # water: 85,5 × 150 / 100
    assert_select "#menu_grid tbody tr:first-child td", text: "1 983 000"   # retinol
    assert_select "#menu_grid tbody tr:first-child td a[href=?]", food_path(foods(:one)), text: "09003"
    assert_select "#menu_grid tbody tr:first-child td.menu-grid-name", "Яблуко"
    assert_select "#menu_grid tbody tr:last-child td:empty", 5              # banana: no group, no nutrients
    assert_select "#menu_grid tfoot th", "Разом"
    assert_select "#menu_grid tfoot td", text: "250"
    assert_select "#menu_grid tfoot td", text: "0,45"                       # protein
  end

  test "grid downloads as a CSV for Excel" do
    get grid_menu_path(menus(:one))
    assert_select ".card-header a.btn[href=?]", grid_menu_path(menus(:one), format: :csv), text: /Завантажити CSV/

    get grid_menu_path(menus(:one), format: :csv)
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_includes response.headers["Content-Disposition"], 'attachment; filename="menu-M1-grid.csv"'
    body = response.body.force_encoding("UTF-8")
    assert body.start_with?("﻿")
    rows = CSV.parse(body.delete_prefix("﻿"), col_sep: ";")
    assert_equal [ "День", "Прийом", "Страва", "Варіант" ], rows.first.first(4)
    assert_equal [ "7", "1", "1", "1", "USD", "09003", "A", "Яблуко", "150" ], rows.second.first(9)
    assert_includes rows.second, "1983000"
    assert_includes rows.second, "128,25"
    assert_equal [ "Разом", nil, nil, nil, nil, nil, nil, nil, "150" ], rows.last.first(9)
  end

  test "grid says when the menu has no foods" do
    menus(:one).menu_items.delete_all
    get grid_menu_path(menus(:one))
    assert_select ".card-body p", "У меню ще немає продуктів."
    assert_select "#menu_grid", 0
  end
end
