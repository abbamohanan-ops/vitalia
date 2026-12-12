-- Tighten execution privileges for the profile access helpers.
-- RLS policies call these functions as the authenticated database role.
revoke all on function public.can_access_health_profile(uuid) from public;
revoke all on function public.can_edit_health_profile(uuid) from public;
grant execute on function public.can_access_health_profile(uuid) to authenticated;
grant execute on function public.can_edit_health_profile(uuid) to authenticated;
