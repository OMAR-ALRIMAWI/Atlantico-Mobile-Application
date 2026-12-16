-- Anonymous reads must never call the authenticated-only draft helper.
drop policy images_read on public.listing_images;
create policy listing_images_ready_read on public.listing_images
  for select to anon, authenticated
  using (upload_state = 'ready' and app_private.can_read_listing(listing_id));
create policy listing_images_draft_owner_read on public.listing_images
  for select to authenticated
  using (app_private.owns_draft(listing_id));
