# PDF of the menu report: the overview as label / value rows, the nutrient table grouped like the page, the weight
# chart drawn with Prawn and the menu's foods. DejaVu Sans covers Cyrillic, Prawn's built-in fonts do not.
class MenuReportPdf
  FONT_DIR = Rails.root.join("vendor/fonts")
  MUTED = "6C757D"
  BORDER = "DEE2E6"
  TINT = "F1F3F5"
  TEXT = "1F2A28"
  # Column widths in shares of the page width, and the right-aligned amount columns
  NUTRIENT_WIDTHS = [ 0.4, 0.08, 0.13, 0.13, 0.13, 0.13 ].freeze
  NUTRIENT_AMOUNTS = 2..5
  FOOD_WIDTHS = [ 0.12, 0.12, 0.13, 0.13, 0.5 ].freeze
  FOOD_AMOUNTS = 2..3
  ENERGY_WIDTHS = [ 0.22, 0.13, 0.12, 0.12, 0.13, 0.14, 0.14 ].freeze
  ENERGY_AMOUNTS = 1..6
  # Weight chart in points: bar area height, room for rotated labels below it and for values above it, axis label width
  CHART_HEIGHT = 180
  CHART_LABELS = 90
  CHART_TOP = 26
  CHART_AXIS = 34
  # Energy pie radius in points
  PIE_RADIUS = 85

  # nutrients: { title:, header:, groups: [[label, rows]] }; foods: { title:, header:, rows:, total: }; cells are text.
  # weight_chart: MenusHelper#menu_report_weight_chart_pdf, or nil for none; energy: { title:, basis:, header:, rows:,
  # total:, bar: [[percent, hex]], note: }, or nil for none; energy_chart: MenusHelper#menu_report_energy_chart, or nil
  def initialize(title:, rows:, nutrients:, foods:, weight_chart: nil, energy: nil, energy_chart: nil)
    @title = title
    @rows = rows
    @nutrients = nutrients
    @foods = foods
    @weight_chart = weight_chart
    @energy = energy
    @energy_chart = energy_chart
  end

  def render
    document = Prawn::Document.new(page_size: "A4", margin: 40, info: { Title: @title })
    document.font_families.update("DejaVu" => {
      normal: FONT_DIR.join("DejaVuSans.ttf").to_s,
      bold: FONT_DIR.join("DejaVuSans-Bold.ttf").to_s
    })
    document.font "DejaVu", size: 11

    document.text @title, size: 16, style: :bold
    document.move_down 12
    overview(document)
    nutrient_table(document) if @nutrients[:groups].any?
    weight_chart(document) if @weight_chart
    energy_table(document) if @energy
    energy_chart(document) if @energy_chart
    food_table(document) if @foods[:rows].any?

    document.render
  end

  private
    def overview(document)
      document.table(@rows, width: document.bounds.width,
                     column_widths: { 0 => document.bounds.width * 0.4 },
                     cell_style: { borders: [ :bottom ], border_color: BORDER, padding: [ 6, 8 ] }) do
        column(0).text_color = MUTED
      end
    end

    def nutrient_table(document)
      section_title(document, @nutrients[:title])
      header = cells(@nutrients[:header], NUTRIENT_AMOUNTS, font_style: :bold, background_color: TINT)
      body = @nutrients[:groups].flat_map do |group, rows|
        [ [ { content: group, colspan: NUTRIENT_WIDTHS.size, font_style: :bold, background_color: TINT } ] ] +
          rows.map { cells(it, NUTRIENT_AMOUNTS) }
      end
      grid(document, [ header, *body ], NUTRIENT_WIDTHS)
    end

    # The weight chart drawn like the page's Chartkick chart: a bar cut at max carries «(не в масштабі)» under its value
    def weight_chart(document)
      chart = @weight_chart
      document.start_new_page if document.cursor < CHART_TOP + CHART_HEIGHT + CHART_LABELS + 60
      section_title(document, chart[:title])
      document.text chart[:basis], size: 9, color: MUTED

      bottom = document.cursor - CHART_TOP - CHART_HEIGHT
      scale = CHART_HEIGHT / chart[:max].to_f
      chart_grid(document, chart[:ticks], bottom, scale)
      slot = (document.bounds.width - CHART_AXIS) / chart[:bars].size
      chart[:bars].each_with_index do |bar, index|
        chart_bar(document, bar, CHART_AXIS + slot * (index + 0.5), slot * 0.7, bottom, scale, chart)
      end

      document.fill_color "000000"
      document.stroke_color "000000"
      document.move_cursor_to bottom - CHART_LABELS
      document.text chart[:note], size: 8, color: MUTED if chart[:note]
    end

    # Horizontal grid lines with their gram labels to the left of the bars
    def chart_grid(document, ticks, bottom, scale)
      document.line_width 0.5
      document.stroke_color BORDER
      document.fill_color MUTED
      document.font_size(8) do
        ticks.each do |value, label|
          y = bottom + value * scale
          document.stroke_horizontal_line CHART_AXIS, document.bounds.width, at: y
          document.draw_text label, at: [ CHART_AXIS - 4 - document.width_of(label), y - 3 ]
        end
      end
    end

    # A bar centred on x, at most max tall, with its value above it and its label rotated 45° below the axis
    def chart_bar(document, bar, x, width, bottom, scale, chart)
      height = [ bar[:value], chart[:max] ].min * scale
      corner = [ x - width / 2, bottom + height ]
      document.transparent(0.8) do
        document.fill_color bar[:color]
        document.fill_rectangle corner, width, height
      end
      document.stroke_color bar[:color]
      document.stroke_rectangle corner, width, height

      document.font_size(7.5) do
        document.fill_color TEXT
        if bar[:value] > chart[:max]
          centered_text(document, bar[:text], x, bottom + height + 12)
          document.fill_color MUTED
          document.font_size(6.5) { centered_text(document, chart[:off_scale], x, bottom + height + 4) }
          document.fill_color TEXT
        else
          centered_text(document, bar[:text], x, bottom + height + 4)
        end
        top = bottom - 6
        document.rotate(45, origin: [ x, top ]) { document.draw_text bar[:label], at: [ x - document.width_of(bar[:label]), top - 3 ] }
      end
    end

    def centered_text(document, text, x, y)
      document.draw_text text, at: [ x - document.width_of(text) / 2, y ]
    end

    # The energy split bar, then the energy sources table with its note
    def energy_table(document)
      section_title(document, @energy[:title])
      document.text @energy[:basis], size: 9, color: MUTED
      document.move_down 6
      top = document.cursor
      @energy[:bar].inject(0) do |x, (share, color)|
        width = document.bounds.width * share / 100
        document.fill_color color
        document.fill_rectangle [ x, top ], width, 6
        x + width
      end
      document.fill_color "000000"
      document.move_down 14

      header = cells(@energy[:header], ENERGY_AMOUNTS, font_style: :bold, background_color: TINT)
      body = @energy[:rows].map { cells(it, ENERGY_AMOUNTS) }
      total = cells(@energy[:total], ENERGY_AMOUNTS, font_style: :bold)
      grid(document, [ header, *body, total ], ENERGY_WIDTHS)
      document.move_down 6
      document.text @energy[:note], size: 8, color: MUTED
    end

    # The energy pie with its legend on the right: slices clockwise from the top, group headers in muted bold
    def energy_chart(document)
      chart = @energy_chart
      document.start_new_page if document.cursor < PIE_RADIUS * 2 + 90
      section_title(document, chart[:title])
      document.text chart[:basis], size: 9, color: MUTED
      document.move_down 10

      top = document.cursor
      center = [ PIE_RADIUS, top - PIE_RADIUS ]
      chart[:slices].inject(0.0) do |from, slice|
        to = from + slice[:fraction] * 360
        pie_slice(document, center, from, to, slice[:color]) if to > from
        to
      end
      energy_legend(document, chart[:legend], PIE_RADIUS * 2 + 40, top)

      document.fill_color "000000"
      document.stroke_color "000000"
      document.move_cursor_to top - PIE_RADIUS * 2 - 12
      document.text chart[:footer], size: 8, color: MUTED
    end

    # A slice between two angles in degrees, clockwise from the top, as a polygon along the arc with a white edge
    def pie_slice(document, center, from, to, color)
      steps = [ ((to - from) / 2).ceil, 1 ].max
      arc = (0..steps).map do |step|
        angle = (from + (to - from) * step / steps) * Math::PI / 180
        [ center[0] + PIE_RADIUS * Math.sin(angle), center[1] + PIE_RADIUS * Math.cos(angle) ]
      end
      document.fill_color color
      document.fill_polygon(center, *arc)
      document.line_width 0.75
      document.stroke_color "FFFFFF"
      document.stroke_polygon(center, *arc)
    end

    def energy_legend(document, rows, left, top)
      width = document.bounds.width - left
      document.bounding_box([ left, top ], width:) do
        rows.each do |row|
          document.move_down 4 if row[:color].nil? || row[:separate]
          y = document.cursor
          if row[:color]
            document.fill_color row[:color].delete_prefix("#")
            document.fill_rectangle [ 0, y - 1 ], 7, 7
          end
          document.fill_color row[:color] ? TEXT : MUTED
          document.font_size(8.5) do
            document.draw_text row[:label], at: [ 12, y - 7 ], style: row[:color] ? :normal : :bold
            document.draw_text row[:text], at: [ width - document.width_of(row[:text]), y - 7 ]
          end
          document.move_down 12
        end
      end
    end

    def food_table(document)
      section_title(document, @foods[:title])
      header = cells(@foods[:header], FOOD_AMOUNTS, font_style: :bold, background_color: TINT)
      body = @foods[:rows].map { cells(it, FOOD_AMOUNTS) }
      total = cells(@foods[:total], FOOD_AMOUNTS, font_style: :bold)
      grid(document, [ header, *body, total ], FOOD_WIDTHS)
    end

    def section_title(document, text)
      document.move_down 20
      document.text text, size: 14, style: :bold
      document.move_down 8
    end

    # A table with the header row repeated on every page, small type and bottom borders
    def grid(document, data, widths)
      width = document.bounds.width
      document.table(data, header: true, width:, column_widths: widths.map { it * width },
                     cell_style: { size: 9, borders: [ :bottom ], border_color: BORDER, padding: [ 4, 6 ] })
    end

    # Cells of a row; the columns in amounts are right-aligned
    def cells(row, amounts, **style)
      row.map.with_index { |text, index| { content: text, align: amounts.cover?(index) ? :right : :left, **style } }
    end
end
