import { Controller } from "@hotwired/stimulus"

// Live portion summary in the menu item form: energy and macros of the chosen food for the entered weight.
// The energy split takes kcal per gram of protein and fat from energyFactors (Nutrient::ENERGY_FACTORS) and the
// carbohydrates' kcal from the food's data-carbs-kcal, whose factor depends on the carbohydrate code
export default class extends Controller {
  static targets = [ "amount", "summary", "share", "segment" ]
  static values = { template: String, shareTemplates: Object, energyFactors: Object }

  connect() {
    this.update()
  }

  update() {
    const food = this.element.querySelector("input[name='menu_item[food_id]']:checked")
    const amount = parseFloat(this.amountTarget.value)
    if (!food || !(amount > 0)) return this.render("", {})

    const portion = (key) => {
      const value = parseFloat(food.dataset[key])
      return Number.isNaN(value) ? null : value * amount / 100
    }
    const values = { energy: portion("energy"), protein: portion("protein"), fat: portion("fat"), carbs: portion("carbs") }
    const text = this.templateValue.replace(/%\{(\w+)\}/g, (_, key) => this.format(values[key]))
    const factors = this.energyFactorsValue
    const shares = {
      energy: this.shares({ protein: (values.protein ?? 0) * factors.protein, fat: (values.fat ?? 0) * factors.fat, carbs: portion("carbsKcal") ?? 0 }),
      weight: this.shares({ protein: values.protein ?? 0, fat: values.fat ?? 0, carbs: values.carbs ?? 0 })
    }
    this.render(text, shares)
  }

  // Percent shares of the parts, or null when there is nothing to split
  shares(parts) {
    const total = Object.values(parts).reduce((sum, part) => sum + part, 0)
    return total > 0 ? Object.fromEntries(Object.entries(parts).map(([ key, part ]) => [ key, part / total * 100 ])) : null
  }

  render(text, shares) {
    this.summaryTarget.textContent = text
    for (const segment of this.segmentTargets) {
      const split = shares[segment.dataset.split]
      segment.style.width = split ? `${split[segment.dataset.key]}%` : "0"
    }
    for (const share of this.shareTargets) {
      const split = shares[share.dataset.split]
      share.textContent = split
        ? this.shareTemplatesValue[share.dataset.split].replace(/%\{(\w+)\}/g, (_, key) => Math.round(split[key]))
        : ""
    }
  }

  format(value) {
    return value == null ? "—" : value.toLocaleString("uk-UA", { maximumFractionDigits: 1 })
  }
}
