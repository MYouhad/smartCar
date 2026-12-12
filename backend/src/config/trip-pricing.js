const fuelPriceDhPerLiter = Object.freeze({
  DIESEL: 16.70,
  ESSENCE: 15.67,
});

const consumptionLitersPer100Km = Object.freeze({
  'CAR:DIESEL': 6,
  'CAR:ESSENCE': 7,
  'MOTORCYCLE:ESSENCE': 3,
});

module.exports = { fuelPriceDhPerLiter, consumptionLitersPer100Km };
