require "rails_helper"

RSpec.describe RetryCrashedJobsJob do
  def failed_job(error, created_at: Time.current, scheduled_at: nil)
    job = SolidQueue::Job.create!(queue_name: "default", class_name: "ProcessWebhookJob", arguments: { "job_class" => "ProcessWebhookJob", "arguments" => [] }, created_at: created_at, scheduled_at: scheduled_at)
    job.ready_execution&.destroy!
    job.scheduled_execution&.destroy!
    job.failed_with(error)
    job
  end

  it "retries jobs whose worker crashed" do
    crashed = failed_job(SolidQueue::Processes::ProcessPrunedError.new(1.hour.ago))

    described_class.perform_now

    expect(crashed.reload).to have_attributes(failed?: false, ready?: true)
  end

  it "retries a delayed retry that was scheduled hours ago and crashed when it ran" do
    crashed = failed_job(SolidQueue::Processes::ProcessMissingError.new, created_at: 6.hours.ago, scheduled_at: 1.minute.ago)

    described_class.perform_now

    expect(crashed.reload).not_to be_failed
  end

  it "leaves jobs that failed with their own error" do
    own_error = failed_job(ArgumentError.new("boom"))

    described_class.perform_now

    expect(own_error.reload).to be_failed
  end

  it "retries a job whose crash was recorded long ago, for example after a night with the jobs process stopped" do
    crashed = failed_job(SolidQueue::Processes::ProcessMissingError.new, created_at: 1.day.ago)

    described_class.perform_now

    expect(crashed.reload).not_to be_failed
  end

  it "gives up on a job that keeps crashing its worker" do
    crashed = failed_job(SolidQueue::Processes::ProcessPrunedError.new(1.hour.ago))
    crashed.update!(arguments: crashed.arguments.merge("crash_retries" => described_class::MAX_CRASH_RETRIES))

    described_class.perform_now

    expect(crashed.reload).to be_failed
  end
end
