-- KOD BUSINESS — espace Administrateur
-- À exécuter dans Supabase > SQL Editor. Ne supprime aucune donnée. Peut être relancé sans risque.
begin;

-- Comptes autorisés. Personne ne peut lire ni modifier cette liste depuis l’application.
create table if not exists public.app_admins (user_id uuid primary key references auth.users(id) on delete cascade, created_at timestamptz not null default now());
alter table public.app_admins enable row level security;
revoke all on public.app_admins from public, anon, authenticated;

create or replace function public.is_app_admin() returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from app_admins where user_id=auth.uid()); $$;

-- Liste des commerces, avec la date de fin de l’abonnement
create or replace function public.admin_shops()
returns table(id uuid, name text, phone text, email text, created_at timestamptz, expires_at timestamptz)
language plpgsql stable security definer set search_path=public as $$
begin
 if not is_app_admin() then raise exception 'Action non autorisée'; end if;
 return query select o.id, o.name, o.phone, w.email, o.created_at, s.expires_at
  from organizations o join subscriptions s on s.organization_id=o.id
  left join lateral (select u.email::text as email from organization_members m join auth.users u on u.id=m.user_id
   where m.organization_id=o.id and m.role='owner' order by m.created_at limit 1) w on true
  order by s.expires_at, o.id;
end $$;

-- Prolonge un abonnement. p_expected est la date affichée : un double appui ne compte qu’une fois.
create or replace function public.admin_activate(p_org uuid, p_months int, p_expected timestamptz) returns timestamptz
language plpgsql security definer set search_path=public as $$
declare v_old timestamptz; v_new timestamptz;
begin
 if not is_app_admin() then raise exception 'Action non autorisée'; end if;
 if p_months is null or p_months not in (2,12) then raise exception 'Durée invalide'; end if;
 select s.expires_at into v_old from subscriptions s where s.organization_id=p_org for update;
 if v_old is null then raise exception 'Commerce introuvable'; end if;
 if v_old is distinct from p_expected then raise exception 'Cet abonnement a déjà changé. Vérifiez la nouvelle date.'; end if;
 v_new := greatest(v_old,now())+make_interval(months=>p_months);
 update subscriptions set expires_at=v_new where organization_id=p_org;
 insert into audit_logs(organization_id,actor_id,action,table_name,record_id,details)
  values(p_org,auth.uid(),'activate_subscription','subscriptions',p_org,jsonb_build_object('months',p_months,'before',v_old,'after',v_new));
 return v_new;
end $$;

revoke execute on function public.is_app_admin(), public.admin_shops(), public.admin_activate(uuid,int,timestamptz) from public, anon;
grant execute on function public.is_app_admin(), public.admin_shops(), public.admin_activate(uuid,int,timestamptz) to authenticated;
commit;

-- Ensuite, pour autoriser un compte, exécuter cette ligne avec son e-mail (ne pas l’écrire dans ce fichier, il est public) :
-- insert into public.app_admins(user_id) select id from auth.users where lower(email)=lower('E-MAIL') on conflict do nothing returning 'OK';
