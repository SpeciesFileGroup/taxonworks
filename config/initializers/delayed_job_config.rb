Delayed::Worker.queue_attributes = {
  dwc_occurrence_index: { priority: 100 }
}

class ExpiredDownloadCleanup < Delayed::Plugin
  callbacks do |lifecycle|
    next_cleanup_at = nil

    lifecycle.before(:loop) do |_worker|
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      next if next_cleanup_at && now < next_cleanup_at

      next_cleanup_at = now + 1.hour.to_i
      Rails.application.executor.wrap { Download.remove_expired }
    rescue StandardError => error
      Rails.logger.error("Expired download cleanup failed (#{error.class}) #{error.message}")
    end
  end
end

Delayed::Worker.plugins << ExpiredDownloadCleanup
