class TrainingEditionsController < ApplicationController
  before_action :prepare

  def new
    @edition = @source.dup
    @edition.name = nil
  end

  def create
    fields = params.expect(training_edition: [ :name, :graduation_hours, minimums: [ *TrainingEdition::BLOCKS.keys.map(&:to_sym), :total ],
      lessons: [ [ :code, :block, :title, :category, :minutes, :maximum, :rule ] ] ])
    rows = fields.fetch(:lessons, []).map do |lesson|
      lesson.to_h.transform_values { |v| v.to_s.strip }.tap { |row| row["code"] = row["code"].to_s.upcase }
    end
    @edition = TrainingEdition.new(name: fields[:name], minimums: fields.fetch(:minimums, {}).to_h,
      lessons: rows)
    @edition.graduation_hours = fields[:graduation_hours] if fields.key?(:graduation_hours)
    if @edition.save
      redirect_to new_training_edition_path(source: @edition.id), notice: "Edition saved. Existing events keep their original edition.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def prepare
      authorize TrainingEdition, :create?
      @source = params[:source].present? ? TrainingEdition.find(params[:source]) : TrainingEdition.baseline
      @editions = TrainingEdition.order(created_at: :desc)
    end
end
