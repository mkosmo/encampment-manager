require "test_helper"
require "rake"

class CapwatchQueueTest < ActiveJob::TestCase
  test "on-demand sync queues a forced refresh even with scheduling disabled" do
    Rails.application.load_tasks unless Rake::Task.task_defined?("capwatch:sync")

    assert_enqueued_with(job: CAPWATCH::SyncJob, args: [ { force: true } ]) do
      Rake::Task["capwatch:sync"].execute
    end
  end

  test "recurring sync respects the configured interval in both environments" do
    schedules = YAML.safe_load_file(Rails.root.join("config/recurring.yml"))
    { "development" => "every day at 1am", "production" => "every day at 2am" }.each do |environment, schedule|
      task = schedules.fetch(environment).fetch("capwatch_sync")
      assert_equal schedule, task.fetch("schedule")
      assert_equal "CAPWATCH::SyncJob", task.fetch("class")
      assert_empty task.fetch("args", [])
    end
  end
end
