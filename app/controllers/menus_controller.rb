class MenusController < ApplicationController
  before_action :set_menu, only: [ :show, :edit, :update, :report, :grid ]

  def index
    @menus = Menu.order(:code)
  end

  def show
    @day = params.fetch(:day, 1).to_i.clamp(1, @menu.days_count)
    @cells = @menu.cells(@day)
  end

  def new
    @menu = Menu.new
  end

  def create
    @menu = Menu.new(menu_params)
    if @menu.save
      redirect_to @menu, notice: t(".created")
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @menu.update(menu_params)
      redirect_to @menu, notice: t(".saved")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def report
    @rows = helpers.menu_report_rows(@menu)
    @nutrient_groups = helpers.menu_report_nutrient_groups(@menu)
    @weight_composition = @menu.weight_composition
    @energy = helpers.menu_report_energy(@menu)
    @energy_chart = helpers.menu_report_energy_chart(@menu)
    @foods = helpers.menu_report_foods(@menu)

    respond_to do |format|
      format.html
      format.pdf do
        send_data report_pdf.render, filename: "menu-#{@menu.code}-report.pdf", type: :pdf, disposition: "attachment"
      end
    end
  end

  def grid
    @grid = helpers.menu_grid(@menu)

    respond_to do |format|
      format.html
      format.csv do
        send_data helpers.menu_grid_csv(@grid), filename: "menu-#{@menu.code}-grid.csv",
          type: "text/csv; charset=utf-8", disposition: "attachment"
      end
    end
  end

  private
    def set_menu
      @menu = Menu.find(params[:id])
    end

    def menu_params
      params.expect(menu: [ :code, :name, :days_count, :meals_per_day, :items_per_meal, :variants_per_item ])
    end

    def report_pdf
      MenuReportPdf.new(
        title: t("menus.report.title"),
        rows: @rows.map { |key, value| [ t("menus.report.#{key}"), value ] },
        nutrients: {
          title: t("menus.report.nutrients_title"),
          header: [ t("foods.nutrients.nutrient"), t("menus.report.nutrients_unit_short"),
                    *%w[total per_day per_meal per_dish].map { t("menus.report.nutrients_#{it}") } ],
          groups: helpers.menu_report_nutrient_text(@nutrient_groups)
        },
        weight_chart: (helpers.menu_report_weight_chart_pdf(@weight_composition) if @weight_composition.any?),
        energy: (energy_pdf if @energy),
        energy_chart: @energy_chart,
        foods: {
          title: t("menus.report.foods_title"),
          header: %w[source code amount share name].map { t("menus.report.foods_#{it}") },
          rows: @foods.map { |food, amount, share| [ food.source_code, food.code, helpers.grams(amount), helpers.percent_share(share), food.name_ukr ] },
          total: [ t("menus.report.foods_total"), "", helpers.grams(@menu.total_amount), helpers.percent_share(100), "" ]
        }
      )
    end

    def energy_pdf
      {
        title: t("menus.report.energy_title"),
        basis: t("menus.report.energy_basis", value: @energy[:per_day]),
        header: %w[source total per_day per_100g share uk_food uk_total].map { t("menus.report.energy_#{it}") },
        rows: @energy[:rows].map { [ it[:label], *it[:cells] ] },
        total: [ t("menus.report.energy_sum"), *@energy[:total] ],
        bar: @energy[:rows].map { [ it[:share], MenusHelper::ENERGY_COLORS[it[:source]].last ] },
        note: t("menus.report.energy_note")
      }
    end
end
