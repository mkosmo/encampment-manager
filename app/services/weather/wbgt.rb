module Weather
  # Outdoor heat-balance estimate, following Liljegren et al. (2008),
  # doi:10.1080/15459620802310770. Solve both sensor balances by bisection.
  # Inputs in Celsius, m/s, hPa and W/m². No on-site instrument is implied.
  class Wbgt
    def self.vapor(celsius)
      6.112 * Math.exp(17.67 * celsius / (243.5 + celsius))
    end

    def self.estimate(temp, dew, wind, solar)
      total, diffuse, normal, pressure = solar.values_at("shortwave_radiation", "diffuse_radiation",
        "direct_normal_irradiance", "surface_pressure")
      return unless [ total, diffuse, normal ].all? { |v| v.is_a?(Numeric) && v.between?(0, 1500) }
      return unless pressure.is_a?(Numeric) && pressure.between?(500, 1100)
      return if diffuse > total || total - diffuse > normal + 1 || temp < 0

      # Approximate two-meter exposure from standard ten-meter station winds.
      speed = [ wind * (2.0 / 10)**0.2, 0.13 ].max
      model = new(temp, dew, speed, pressure)
      reflected = 0.45 * total
      beam = Math.sqrt([ normal**2 - (total - diffuse)**2, 0 ].max)
      globe_flux = 0.95 * (normal / 4.0 + (diffuse + reflected) / 2.0)
      wick_flux = 0.60 * (diffuse + beam / Math::PI + total * 0.007 / (4 * 0.0254) + reflected)
      globe = model.balance(globe_flux, wick: false)
      wet = model.balance(wick_flux, wick: true)
      return unless globe && wet && wet >= 0

      0.7 * wet + 0.2 * globe + 0.1 * temp
    end

    def initialize(temp, dew, speed, pressure)
      @temp, @speed, @pressure = temp, speed, pressure
      @vapor = self.class.vapor(dew)
      @radiant = (0.575 * @vapor**0.143 + 0.999) / 2 * (temp + 273.15)**4
    end

    def balance(solar, wick:)
      low, high = -40.0, wick ? 75.0 : 130.0
      return if flux(low, solar, wick).negative? || flux(high, solar, wick).positive?

      24.times do
        mid = (low + high) / 2
        if flux(mid, solar, wick).positive?
          low = mid
        else
          high = mid
        end
      end
      (low + high) / 2
    end

    private
      def flux(sensor, solar, wick)
        kelvin = 273.15 + (@temp + sensor) / 2
        density = @pressure * 100 / (287.05 * kelvin)
        viscosity = 1.458e-6 * kelvin**1.5 / (kelvin + 110.4)
        diameter = wick ? 0.007 : 0.0508
        reynolds = density * @speed * diameter / viscosity
        prandtl = 0.7366
        nusselt = wick ? 0.281 * reynolds**0.6 * prandtl**0.44 : 2 + 0.6 * Math.sqrt(reynolds) * prandtl**(1.0 / 3)
        transfer = nusselt * viscosity * 1003.5 / (prandtl * diameter)
        radiation = 0.95 * 5.6704e-8 * (@radiant - (sensor + 273.15)**4)
        cooling = 0
        if wick
          diffusion = 2.5e-5 * (kelvin / 298.15)**1.81 * 1013.25 / @pressure
          schmidt = viscosity / (density * diffusion)
          saturated = self.class.vapor(sensor)
          latent = 2.501e6 - 2370 * (kelvin - 273.15)
          cooling = latent * 0.622 / 1003.5 * (saturated - @vapor) / (@pressure - saturated) * (prandtl / schmidt)**0.56
        end
        solar + radiation + transfer * (@temp - sensor - cooling)
      end
  end
end
