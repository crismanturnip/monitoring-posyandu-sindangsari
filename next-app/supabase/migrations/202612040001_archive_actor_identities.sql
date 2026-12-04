-- Keep the author of historical records after their login and profile are removed.
begin;

create table if not exists public.actor_identities (
  id uuid primary key,
  full_name text not null,
  role public.user_role not null,
  archived_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.actor_identities enable row level security;
revoke all on public.actor_identities from anon, authenticated;

insert into public.actor_identities (id, full_name, role)
select id, full_name, role from public.profiles
on conflict (id) do update
  set full_name = excluded.full_name,
      role = excluded.role,
      archived_at = null;

create or replace function public.sync_actor_identity()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    update public.actor_identities
    set archived_at = pg_catalog.now()
    where id = old.id;
    return old;
  end if;

  insert into public.actor_identities (id, full_name, role, archived_at)
  values (new.id, new.full_name, new.role, null)
  on conflict (id) do update
    set full_name = excluded.full_name,
        role = excluded.role,
        archived_at = null;
  return new;
end;
$$;

revoke all on function public.sync_actor_identity() from public, anon, authenticated;
drop trigger if exists sync_actor_identity_after_profile_change on public.profiles;
create trigger sync_actor_identity_after_profile_change
after insert or update of full_name, role or delete on public.profiles
for each row execute function public.sync_actor_identity();

-- These columns record who performed an action; they are not login permissions.
-- Keeping their UUIDs unchanged preserves the original author of every record.
alter table public.profiles
  drop constraint if exists profiles_approved_by_fkey,
  add constraint profiles_approved_by_fkey
    foreign key (approved_by) references public.actor_identities(id) on delete restrict;

alter table public.kader_assignments
  drop constraint if exists kader_assignments_assigned_by_fkey,
  add constraint kader_assignments_assigned_by_fkey
    foreign key (assigned_by) references public.actor_identities(id) on delete restrict;

alter table public.child_measurements
  drop constraint if exists child_measurements_recorded_by_fkey,
  add constraint child_measurements_recorded_by_fkey
    foreign key (recorded_by) references public.actor_identities(id) on delete restrict;

alter table public.pregnancy_visits
  drop constraint if exists pregnancy_visits_recorded_by_fkey,
  add constraint pregnancy_visits_recorded_by_fkey
    foreign key (recorded_by) references public.actor_identities(id) on delete restrict;

alter table public.elderly_examinations
  drop constraint if exists elderly_examinations_recorded_by_fkey,
  add constraint elderly_examinations_recorded_by_fkey
    foreign key (recorded_by) references public.actor_identities(id) on delete restrict;

alter table public.schedules
  drop constraint if exists schedules_created_by_fkey,
  add constraint schedules_created_by_fkey
    foreign key (created_by) references public.actor_identities(id) on delete restrict;

alter table public.activity_logs
  drop constraint if exists activity_logs_actor_id_fkey,
  add constraint activity_logs_actor_id_fkey
    foreign key (actor_id) references public.actor_identities(id) on delete restrict;

alter table public.kader_transfer_requests
  drop constraint if exists kader_transfer_requests_decided_by_fkey,
  add constraint kader_transfer_requests_decided_by_fkey
    foreign key (decided_by) references public.actor_identities(id) on delete restrict;

commit;
