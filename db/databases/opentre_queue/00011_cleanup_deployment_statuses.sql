-- 00011_cleanup_deployment_statuses.sql

-- migrate:up

create function queue.cleanup_deployment_statuses
(
    p_older_than interval default interval '30 days'
)
returns integer
language plpgsql security definer set search_path = queue as
$$
declare
    v_count integer;
begin

    delete from queue.deployment_statuses
    where consumed = true
    and created_at < now() - p_older_than;

    get diagnostics v_count = row_count;

    return v_count;

end;
$$;

-- migrate:down
