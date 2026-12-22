module TrainingSchedulesHelper
  def training_options(edition)
    edition.lessons.group_by { |row| row["block"] }.map do |block, rows|
      choices = rows.map do |row|
        time = row.values_at("minutes", "maximum").compact_blank.join("–")
        label = [ row["code"], row["title"], ("#{time} min" if time.present?), TrainingEdition::RULES.fetch(row["rule"]) ]
        [ label.compact.join(" · "), row["code"] ]
      end
      [ TrainingEdition::BLOCKS.fetch(block, "Administration"), choices ]
    end
  end

  def training_hours(minutes)
    format("%d:%02d", *minutes.to_i.divmod(60))
  end
end
