-- 00006_cleanup_deployment_requests.sql

-- migrate:up

create function queue.cleanup_deployment_requests
(
    p_older_than interval default interval '30 days'
)
returns integer
language plpgsql security definer set search_path = queue as
$$
declare
    v_count integer;
begin

    delete from queue.deployment_requests
    where status in ('done', 'failed')
    and updated_at < now() - p_older_than;

    get diagnostics v_count = row_count;

    return v_count;

end;
$$;

-- migrate:down
