-- 00004_dequeue_deployment_request.sql

-- migrate:up

create function queue.dequeue_deployment_request
(
    p_lock_owner    text,
    p_lock_duration interval default interval '2 hours'
)
returns table
(
    id              uuid,
    resource_id     uuid,
    operation_id    uuid,
    step_id         text,
    action          text,
    payload         jsonb,
    status          text,
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz,
    updated_at      timestamptz
)
language plpgsql security definer set search_path = queue as
$$
begin

    return query
    with candidate as
    (
      select r.id
      from queue.deployment_requests r
      where (r.status = 'pending' or (r.status = 'processing' and r.lock_expires_at <= now()))
      and r.resource_id not in   -- prevent the same resource from being processed concurrently
      (
        select r2.resource_id
        from queue.deployment_requests r2
        where r2.status = 'processing'
        and r2.lock_expires_at > now()
      )
      order by r.created_at
      limit 1
      for update skip locked
    )
    update queue.deployment_requests q
    set
      status          = 'processing',
      locked_by       = p_lock_owner,
      lock_expires_at = now() + p_lock_duration,
      updated_at      = now()
    from candidate c
    where q.id = c.id
    returning
      q.id,
      q.resource_id,
      q.operation_id,
      q.step_id,
      q.action,
      q.payload,
      q.status,
      q.locked_by,
      q.lock_expires_at,
      q.created_at,
      q.updated_at;

end;
$$;

-- migrate:down
