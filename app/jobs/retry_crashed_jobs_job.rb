class RetryCrashedJobsJob < ApplicationJob
  CRASH_ERRORS = %w[
    SolidQueue::Processes::ProcessExitError
    SolidQueue::Processes::ProcessMissingError
    SolidQueue::Processes::ProcessPrunedError
  ].freeze
  MAX_CRASH_RETRIES = 3

  queue_as :default

  def perform
    SolidQueue::FailedExecution.includes(:job).find_each do |failed|
      retry_crashed(failed) if CRASH_ERRORS.include?(failed.exception_class)
    end
  end

  private

  def retry_crashed(failed)
    job = failed.job
    crash_retries = job.arguments["crash_retries"].to_i
    return if crash_retries >= MAX_CRASH_RETRIES

    job.update!(arguments: job.arguments.merge("crash_retries" => crash_retries + 1))
    failed.retry
  end
end
