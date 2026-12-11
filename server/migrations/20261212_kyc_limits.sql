-- Identity documents: images only, 5 MB max (the bucket had no limits).
update storage.buckets
   set file_size_limit = 5242880,
       allowed_mime_types = array['image/jpeg','image/png','image/webp']
 where id = 'kyc';
