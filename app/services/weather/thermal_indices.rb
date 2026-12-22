module Weather
  module ThermalIndices
    # NWS wind chill is defined only at or below 50 F and above 3 mph.
    def wind_chill
      return unless air && air <= 50 && mph && mph > 3

      (35.74 + 0.6215 * air + (0.4275 * air - 35.75) * mph**0.16).round(1)
    end

    def cold
      return unless air && mph

      value = wind_chill || air
      return :extreme if value <= -21
      return :high if value < 0
      return :moderate if value <= 20
      :low if value <= 40
    end

    # https://www.wpc.ncep.noaa.gov/html/heatindex_equation.shtml
    def heat_index
      t = air
      h = humidity
      return unless t && h

      simple = (t + 61 + (t - 68) * 1.2 + 0.094 * h) / 2
      return if (simple + t) / 2 < 80

      index = -42.379 + 2.04901523 * t + 10.14333127 * h - 0.22475541 * t * h -
        0.00683783 * t**2 - 0.05481717 * h**2 + 0.00122874 * t**2 * h +
        0.00085282 * t * h**2 - 0.00000199 * t**2 * h**2
      index -= (13 - h) / 4 * Math.sqrt((17 - (t - 95).abs) / 17) if h < 13 && t.between?(80, 112)
      index += (h - 85) / 10 * (87 - t) / 5 if h > 85 && t.between?(80, 87)
      index.round(1)
    end

    def heat
      value = heat_index
      return unless value
      return :extreme if value > 115
      return :high if value >= 103
      return :moderate if value > 90
      :low if value >= 85
    end
  end
end
