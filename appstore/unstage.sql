-- Removes everything stage.sql created. The families go first: an owner
-- cannot be deleted while a family still points at it.
delete from auth.users u
where u.is_anonymous
  and exists (
    select 1 from family_members m
    join families f on f.id = m.family_id
    join auth.users o on o.id = f.owner_id
    where m.user_id = u.id and o.raw_user_meta_data ? 'store_shots'
  )
  and not exists (
    select 1 from family_members m
    join families f on f.id = m.family_id
    join auth.users o on o.id = f.owner_id
    where m.user_id = u.id and not (o.raw_user_meta_data ? 'store_shots')
  )
  and not (u.raw_user_meta_data ? 'store_shots');

delete from families
where owner_id in (select id from auth.users where raw_user_meta_data ? 'store_shots');

delete from auth.users where raw_user_meta_data ? 'store_shots';
