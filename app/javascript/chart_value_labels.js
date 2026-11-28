// Chart.js plugin: draws each bar's value above it and keeps category labels whole (Chartkick cuts them with "...").
// On for a chart with library: { plugins: { valueLabels: { offScale: "…" } } }; a bar taller than the y axis gets
// offScale as a second line
import "Chart.bundle"

const format = value => value.toLocaleString("uk-UA", { minimumFractionDigits: 1, maximumFractionDigits: 1 })

window.Chart.register({
  id: "valueLabels",
  beforeInit(chart, _args, options) {
    if (!options.offScale) return

    chart.config.options.scales.x.ticks.callback = function (value) { return this.getLabelForValue(value) }
  },
  afterDatasetsDraw(chart, _args, options) {
    if (!options.offScale) return

    const { ctx, chartArea } = chart
    const meta = chart.getDatasetMeta(0)
    const max = chart.scales.y.max
    ctx.save()
    ctx.textAlign = "center"
    meta.data.forEach((bar, index) => {
      const value = meta.controller.getParsed(index).y
      const y = Math.max(bar.y, chartArea.top) - 6
      ctx.font = "12px system-ui, sans-serif"
      ctx.fillStyle = "#1f2a28"
      if (value > max) {
        ctx.fillText(format(value), bar.x, y - 14)
        ctx.font = "11px system-ui, sans-serif"
        ctx.fillStyle = "#5f6b68"
        ctx.fillText(options.offScale, bar.x, y)
      } else {
        ctx.fillText(format(value), bar.x, y)
      }
    })
    ctx.restore()
  }
})
