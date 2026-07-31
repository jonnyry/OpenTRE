-- 00005_complete_deployment_request.sql

-- migrate:up

create function queue.complete_deployment_request
(
    p_id        uuid,
    p_succeeded boolean
)
returns void
language plpgsql security definer set search_path = queue as
$$
begin

    update queue.deployment_requests
    set
      status          = case when p_succeeded then 'done' else 'failed' end,
      locked_by       = null,
      lock_expires_at = null,
      updated_at      = now()
    where id = p_id;

end;
$$;

-- migrate:down
