-- 00012_schedule_cleanup.sql

-- migrate:up

select cron.schedule
(
  'cleanup-deployment-requests',
  '0 23 * * *',
  'select queue.cleanup_deployment_requests();'
);

select cron.schedule
(
  'cleanup-deployment-statuses',
  '15 23 * * *',
  'select queue.cleanup_deployment_statuses();'
);

-- migrate:down
