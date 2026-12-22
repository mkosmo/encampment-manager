class DirectoryRefreshesController < SysopController
  def show
    @snapshot = CAPWATCH::Snapshot.select(:downloaded_at, :updated_at, :counts).first
    @configured = credentials_configured?
    @pending = sync_pending?
  end

  def create
    if !credentials_configured?
      redirect_to admin_capwatch_path, alert: "CAPWATCH credentials are missing.", status: :see_other
    elsif sync_pending?
      redirect_to admin_capwatch_path, notice: "A CAPWATCH refresh is already queued or running.", status: :see_other
    elsif (job = CAPWATCH::SyncJob.perform_later(force: true))
      Rails.logger.info("CAPWATCH refresh requested by user #{current_user.id}, job #{job.job_id}")
      redirect_to admin_capwatch_path, notice: "CAPWATCH refresh queued. Check Mission Control for progress.", status: :see_other
    else
      enqueue_failed
    end
  rescue SolidQueue::Job::EnqueueError
    enqueue_failed
  end

  private
    def credentials_configured?
      Setting.where(key: %w[capwatch.username capwatch.password], secret: true).distinct.count(:key) == 2
    end

    def sync_pending?
      return false unless CAPWATCH::SyncJob.queue_adapter_name == "solid_queue"

      SolidQueue::Job.where(class_name: CAPWATCH::SyncJob.name, finished_at: nil).where.missing(:failed_execution).exists?
    end

    def enqueue_failed
      redirect_to admin_capwatch_path, alert: "Could not queue the CAPWATCH refresh. Check Mission Control.", status: :see_other
    end
end
