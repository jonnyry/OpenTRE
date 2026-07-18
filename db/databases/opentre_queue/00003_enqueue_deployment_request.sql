-- 00003_enqueue_deployment_request.sql

-- migrate:up

create function queue.enqueue_deployment_request
(
    p_resource_id   uuid,
    p_operation_id  uuid,
    p_step_id       text,
    p_action        text,
    p_payload       jsonb
)
returns uuid
language plpgsql security definer set search_path = queue as
$$
declare
    v_id uuid;
begin

    insert into queue.deployment_requests
    (
      resource_id,
      operation_id,
      step_id,
      action,
      payload
    )
    values
    (
      p_resource_id,
      p_operation_id,
      p_step_id,
      p_action,
      p_payload
    )
    returning id into v_id;

    perform pg_notify('deployment_requests', p_resource_id::text);
    return v_id;

end;
$$;

-- migrate:down
