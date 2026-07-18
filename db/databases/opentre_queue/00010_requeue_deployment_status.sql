-- 00010_requeue_deployment_status.sql

-- migrate:up

create function queue.requeue_deployment_status
(
    p_id uuid
)
returns void
language plpgsql security definer set search_path = queue as
$$
begin

    update queue.deployment_statuses
    set
      locked_by       = null,
      lock_expires_at = null
    where id = p_id;

end;
$$;

-- migrate:down
