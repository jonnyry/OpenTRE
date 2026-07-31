-- 00007_enqueue_deployment_status.sql

-- migrate:up

create function queue.enqueue_deployment_status
(
    p_operation_id uuid,
    p_step_id      text,
    p_resource_id  uuid,
    p_status       text,
    p_message      text,
    p_outputs      jsonb default null
)
returns uuid
language plpgsql security definer set search_path = queue as
$$
declare
    v_id uuid;
begin

    insert into queue.deployment_statuses
    (
      operation_id,
      step_id,
      resource_id,
      status,
      message,
      outputs
    )
    values
    (
      p_operation_id,
      p_step_id,
      p_resource_id,
      p_status,
      p_message,
      p_outputs
    )
    returning id into v_id;

    perform pg_notify('deployment_statuses', p_operation_id::text);

    return v_id;

end;
$$;

-- migrate:down
