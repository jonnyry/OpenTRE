-- 00008_dequeue_deployment_statuses.sql

-- migrate:up

create function queue.dequeue_deployment_statuses
(
    p_lock_owner    text,
    p_limit         integer  default 10,
    p_lock_duration interval default interval '5 minutes'
)
returns table
(
    id              uuid,
    operation_id    uuid,
    step_id         text,
    resource_id     uuid,
    status          text,
    message         text,
    outputs         jsonb,
    consumed        boolean,
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz
)
language plpgsql security definer set search_path = queue as
$$
begin

    return query
    with candidate as
    (
      select s.id
      from queue.deployment_statuses s
      where s.consumed = false
      and s.operation_id not in
      (
        select s2.operation_id
        from queue.deployment_statuses s2
        where s2.consumed = false
        and s2.locked_by is not null
        and s2.lock_expires_at > now()
      )
      order by s.created_at
      limit p_limit
      for update skip locked
    )
    update queue.deployment_statuses q
    set
      locked_by       = p_lock_owner,
      lock_expires_at = now() + p_lock_duration
    from candidate c
    where q.id = c.id
    returning
      q.id,
      q.operation_id,
      q.step_id,
      q.resource_id,
      q.status,
      q.message,
      q.outputs,
      q.consumed,
      q.locked_by,
      q.lock_expires_at,
      q.created_at;

end;
$$;

-- migrate:down
