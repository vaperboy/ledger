create function private.forget_words() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.chat_messages where sender_id = new.id and kind = 'text';
  delete from public.home_notes where author_id = new.id;
  update public.election_candidates set manifesto = '' where candidate_id = new.id and manifesto <> '';
  update public.association_applications set note = '' where applicant_id = new.id and note <> '';
  return null;
end $$;
revoke all on function private.forget_words() from public, anon, authenticated;

create trigger forget_words after update of deleted_at on public.profiles
  for each row when (new.deleted_at is not null and old.deleted_at is null) execute function private.forget_words();

delete from public.chat_messages m using public.profiles p where p.id = m.sender_id and p.deleted_at is not null and m.kind = 'text';
delete from public.home_notes n using public.profiles p where p.id = n.author_id and p.deleted_at is not null;
update public.election_candidates c set manifesto = '' from public.profiles p where p.id = c.candidate_id and p.deleted_at is not null and c.manifesto <> '';
update public.association_applications a set note = '' from public.profiles p where p.id = a.applicant_id and p.deleted_at is not null and a.note <> '';
