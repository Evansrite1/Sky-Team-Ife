-- =====================================================================
-- Sky Team Ife - Senior Managers and Team Leaders change their own status;
-- becoming a Director needs a Director in their zone to say yes
--
-- * Everybody who signs up under an office is a Senior Manager, a Team
--   Leader or an Executive Manager. "Team Leader" is a new rank.
-- * They change their own status from their dashboard (set_my_rank).
-- * Asking to become a Director sends a request. A Director of THEIR zone
--   (or a Director who looks after every zone, or the Super Admin) accepts
--   or declines it. Nothing changes until then.
--
-- Run after the earlier parts (it is part of RUN-THIS-ONCE.sql).
-- Safe to run twice.
-- =====================================================================

-- A new enum value has to be committed before anything can use it, so it
-- sits on its own, outside the transaction below.
alter type distributor_status add value if not exists 'Team Leader';

begin;

alter table profiles add column if not exists upgrade_note text not null default '';

-- ---------------------------------------------------------------------
-- Change your own status
-- ---------------------------------------------------------------------
create or replace function set_my_rank(p_rank text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_me profiles%rowtype;
begin
  select * into v_me from profiles where id = auth.uid();
  if v_me.id is null or v_me.role::text <> 'member' then
    return jsonb_build_object('ok', false, 'error', 'Only a Senior Manager, Team Leader or Executive Manager can change this.');
  end if;
  if p_rank not in ('Senior Manager', 'Team Leader', 'Executive Manager') then
    return jsonb_build_object('ok', false, 'error', 'Pick Senior Manager, Team Leader or Executive Manager. To become a Director, ask for it.');
  end if;
  perform set_config('sti.member_join', '1', true);
  update profiles set rank = p_rank where id = auth.uid();
  if v_me.distributor_id is not null then
    update distributors set status = p_rank::distributor_status where id = v_me.distributor_id;
  end if;
  return jsonb_build_object('ok', true, 'rank', p_rank);
end $$;

-- ---------------------------------------------------------------------
-- Ask to become a Director. A request only; a Director decides.
-- ---------------------------------------------------------------------
create or replace function apply_director()
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_me profiles%rowtype;
begin
  select * into v_me from profiles where id = auth.uid();
  if v_me.id is null or v_me.role::text <> 'member' then
    return jsonb_build_object('ok', false, 'error', 'Only members can ask for this.');
  end if;
  if v_me.upgrade_status = 'pending' then
    return jsonb_build_object('ok', true, 'already', true);
  end if;
  perform set_config('sti.member_join', '1', true);
  update profiles set upgrade_status = 'pending', upgrade_at = now(), upgrade_note = '' where id = auth.uid();
  return jsonb_build_object('ok', true, 'pending', true);
end $$;

create or replace function cancel_director_request()
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if my_role()::text <> 'member' then
    return jsonb_build_object('ok', false, 'error', 'Only members can do this.');
  end if;
  perform set_config('sti.member_join', '1', true);
  update profiles set upgrade_status = 'none' where id = auth.uid() and upgrade_status = 'pending';
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------
-- Who may decide: the Super Admin, a Director of the same zone, or a
-- Director who looks after every zone (no zone of their own).
-- ---------------------------------------------------------------------
create or replace function can_decide_director(p_center uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(
    my_role()::text = 'super_admin'
    or (my_role()::text = 'platform_admin' and (my_center() is null or my_center() = p_center)),
    false);
$$;

create or replace function review_director_application(p_user uuid, p_approve boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_p profiles%rowtype;
begin
  select * into v_p from profiles where id = p_user;
  if v_p.id is null or v_p.role::text <> 'member' or v_p.upgrade_status <> 'pending' then
    return jsonb_build_object('ok', false, 'error', 'There is no waiting request from this person.');
  end if;
  if not can_decide_director(v_p.center_id) then
    return jsonb_build_object('ok', false, 'error', 'Only a Director of their zone can decide this.');
  end if;
  perform set_config('sti.member_join', '1', true);
  if p_approve then
    if v_p.distributor_id is not null then
      update distributors set status = 'Director' where id = v_p.distributor_id;
    end if;
    update profiles
       set role = 'platform_admin'::user_role, member_office_id = null, rank = null,
           distributor_id = null, upgrade_status = 'approved', upgrade_note = ''
     where id = p_user;
  else
    update profiles set upgrade_status = 'declined', upgrade_note = 'A Director turned this request down.' where id = p_user;
  end if;
  return jsonb_build_object('ok', true, 'approved', p_approve);
end $$;

-- The requests a Director (or the Super Admin) is allowed to decide.
create or replace function director_requests()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if my_role()::text not in ('super_admin', 'platform_admin') then
    raise exception 'Not allowed.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.full_name, 'phone', p.phone, 'rank', p.rank,
      'office', (select o.name from offices o where o.id = p.member_office_id),
      'zone', (select c.name from centers c where c.id = p.center_id),
      'at', p.upgrade_at) order by p.upgrade_at)
    from profiles p
    where p.role::text = 'member' and p.upgrade_status = 'pending'
      and can_decide_director(p.center_id)), '[]'::jsonb);
end $$;

commit;
