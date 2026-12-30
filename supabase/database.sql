-- =====================================================================
--  Ikanku: database untuk Supabase
--  Cara pakai: Supabase > SQL Editor > New query > tempel semua > Run
--  Aman dijalankan ulang (data yang sudah ada tidak ditimpa).
-- =====================================================================
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- Semua tabel ada di skema "ik" yang TIDAK bisa diakses langsung dari internet.
-- Situs hanya boleh memanggil dua fungsi: public.ik_data dan public.ik_api
create schema if not exists ik;
revoke all on schema ik from public;

create table if not exists ik.produk(
  nomor int primary key, nama text not null, harga int not null,
  diskon int not null default 0, tersedia int not null default 1,
  jenis text default '-', ukuran text default '-', isi text default '-',
  deskripsi text default '', gambar text not null);
create table if not exists ik.pembeli(
  id bigint generated always as identity primary key, hp text unique not null,
  nama text not null, alamat text not null, gps text default '',
  level text not null default 'user' check (level in ('user','admin')),
  token text, gagal int not null default 0, kunci timestamptz,
  dibuat timestamptz not null default now());
create table if not exists ik.pesanan(
  id bigint generated always as identity primary key, token text not null,
  data jsonb not null default '{}', dibuat timestamptz not null default now());
create table if not exists ik.riwayat_login(
  id bigint generated always as identity primary key, pembeli_id bigint not null,
  hp text, level text, masuk timestamptz not null default now(), keluar timestamptz);
create table if not exists ik.pengunjung(token text primary key, dibuat timestamptz not null default now());
create table if not exists ik.atur(k text primary key, v jsonb not null);
create table if not exists ik.admin(
  hp text primary key, pin_hash text not null,
  gagal int not null default 0, kunci timestamptz);

alter table ik.produk enable row level security;
alter table ik.pembeli enable row level security;
alter table ik.pesanan enable row level security;
alter table ik.riwayat_login enable row level security;
alter table ik.pengunjung enable row level security;
alter table ik.atur enable row level security;
alter table ik.admin enable row level security;

-- Titik toko (untuk ongkir) dan tarif per km
insert into ik.atur(k,v) values('ongkir','{"rate":200,"free":false,"toko":"0.889396, 101.255013"}')
on conflict (k) do nothing;

-- PRODUK AWAL.  >>> GANTI HARGA (angka 14900) SEBELUM MENEKAN RUN <<<
-- (bisa juga diubah nanti lewat menu Admin > Harga & Foto)
insert into ik.produk(nomor,nama,harga,jenis,deskripsi,gambar) values
 (0,'Fillet lele segar bumbu kuning',14900,'Lele','Fillet lele segar berbumbu kuning, siap goreng.','img/produk/0aa2d14d270c6bbe4921a2561ac79b72.jpg'),
 (1,'Lele goreng bumbu kuning',14900,'Lele','Lele berbumbu kuning, gurih dan lezat.','img/produk/0b53e37c48cef304c23a7acbd1aaea45.jpg'),
 (2,'Lele goreng bumbu kuning siap santap',14900,'Lele','Sudah digoreng matang, tinggal disantap.','img/produk/20036fc628693f5a54321bbcc1ddb9e3.jpg'),
 (3,'Fillet lele goreng',14900,'Lele','Fillet lele goreng tanpa repot.','img/produk/a47d0eb189af8380b8944da2f9e7dd75.jpg'),
 (4,'Lele bumbu kuning',14900,'Lele','Lele segar dengan bumbu kuning meresap.','img/produk/c3fc744613e6fd99fb27a3a8c3485a80.jpg'),
 (5,'Lele segar',14900,'Lele','Lele segar, bersih, siap masak.','img/produk/e3d57d2718e1535dc3d639610fb74cbc.jpg')
on conflict (nomor) do nothing;

-- ---------- fungsi bantu (tidak bisa dipanggil dari internet) ----------

-- Daftarkan / ganti admin. Jalankan terpisah di SQL Editor:
--   select ik.atur_admin('08xxxxxxxxxx','123456');
create or replace function ik.atur_admin(p_hp text, p_pin text) returns text
language plpgsql set search_path = ik, extensions, public as $$
declare v_hp text := regexp_replace(regexp_replace(p_hp,'\D','','g'),'^62','0');
begin
  if length(v_hp) < 9 or p_pin !~ '^\d{6}$' then raise exception 'Nomor HP atau PIN (6 angka) tidak benar'; end if;
  insert into ik.admin(hp,pin_hash) values(v_hp, crypt(p_pin, gen_salt('bf')))
    on conflict (hp) do update set pin_hash = excluded.pin_hash, gagal = 0, kunci = null;
  update ik.pembeli set level = 'admin', token = null where hp = v_hp;
  return 'Admin diatur: ' || v_hp;
end $$;

create or replace function ik.token_baru() returns text
language sql volatile set search_path = ik, extensions, public as
$$ select encode(gen_random_bytes(16),'hex') $$;

-- jarak (km) dari dua teks yang berisi "lat,lon"
create or replace function ik.jarak(a text, b text) returns double precision
language plpgsql immutable as $$
declare r text := '(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)';
  x text[] := regexp_match(a, r); y text[] := regexp_match(b, r);
  la1 float8; lo1 float8; la2 float8; lo2 float8;
begin
  if x is null or y is null then return null; end if;
  la1 := radians(x[1]::float8); lo1 := radians(x[2]::float8);
  la2 := radians(y[1]::float8); lo2 := radians(y[2]::float8);
  return 12742 * asin(least(1, sqrt(sin((la2-la1)/2)^2 + cos(la1)*cos(la2)*sin((lo2-lo1)/2)^2)));
end $$;

-- PIN admin. Mengembalikan pesan galat, atau null jika benar.
create or replace function ik.cek_pin(p_hp text, p_pin text) returns text
language plpgsql set search_path = ik, extensions, public as $$
declare a ik.admin;
begin
  select * into a from ik.admin where hp = p_hp for update;
  if a.kunci > now() then return 'Terlalu banyak percobaan PIN. Coba lagi 15 menit lagi.'; end if;
  if coalesce(p_pin,'') = '' then return 'Masukkan PIN admin.'; end if;
  if crypt(p_pin, a.pin_hash) = a.pin_hash then
    update ik.admin set gagal = 0, kunci = null where hp = a.hp; return null;
  end if;
  update ik.admin set gagal = (a.gagal+1) % 5,
    kunci = case when a.gagal+1 >= 5 then now() + interval '15 minutes' end where hp = a.hp;
  return 'PIN salah. Coba lagi.';
end $$;

create or replace function ik.statistik() returns jsonb
language sql stable set search_path = ik, extensions, public as
$$ select jsonb_build_object('pengunjung', (select count(*) from ik.pengunjung)) $$;

create or replace function ik.masuk_(p_id bigint, p_catat boolean) returns jsonb
language plpgsql set search_path = ik, extensions, public as $$
declare u ik.pembeli; adm boolean;
begin
  select * into u from ik.pembeli where id = p_id;
  adm := exists(select 1 from ik.admin where hp = u.hp);
  if u.token is null then u.token := ik.token_baru(); end if;
  u.level := case when adm then 'admin' else 'user' end;
  update ik.pembeli set token = u.token, level = u.level where id = u.id;
  if p_catat then insert into ik.riwayat_login(pembeli_id,hp,level) values(u.id,u.hp,u.level); end if;
  return jsonb_build_object('token', u.token, 'admin', adm,
    'user', jsonb_build_object('nama',u.nama,'hp',u.hp,'alamat',u.alamat,'gps',u.gps));
end $$;

-- ---------- fungsi yang dipanggil situs ----------

create or replace function public.ik_data(p_token text) returns jsonb
language plpgsql security definer set search_path = ik, extensions, public as $$
declare me ik.pembeli; adm boolean := false; maks int; o jsonb;
  pp jsonb := '[]'; ii jsonb := '[]'; dd jsonb := '[]'; inf jsonb := '[]'; x ik.produk;
begin
  if p_token is null or p_token !~ '^[a-f0-9]{32}$' then return jsonb_build_object('pesan','Sesi tidak sah.'); end if;
  insert into ik.pengunjung(token) values(p_token) on conflict do nothing;
  select * into me from ik.pembeli where token = p_token;
  adm := coalesce(me.level = 'admin', false);
  select coalesce(max(nomor),-1) into maks from ik.produk;
  for n in 0..maks loop
    select * into x from ik.produk where nomor = n;
    if not found then
      pp := pp || '[["(dihapus)",0,0,0]]'::jsonb; ii := ii || '["img/logo.png"]'::jsonb;
      dd := dd || '[""]'::jsonb; inf := inf || '[["-","-","-"]]'::jsonb;
    else
      pp := pp || jsonb_build_array(jsonb_build_array(x.nama,x.harga,x.diskon,x.tersedia));
      ii := ii || to_jsonb(x.gambar); dd := dd || to_jsonb(x.deskripsi);
      inf := inf || jsonb_build_array(jsonb_build_array(x.jenis,x.ukuran,x.isi));
    end if;
  end loop;
  select coalesce(jsonb_agg(s.data || jsonb_build_object('milik', s.token = p_token) order by s.id desc),'[]')
    into o from (select * from ik.pesanan where adm or token = p_token order by id desc limit 200) s;
  return jsonb_build_object(
    'stat', ik.statistik(),
    'produk', jsonb_build_object('P',pp,'I',ii,'D',dd,'INFO',inf),
    'ongkir', (select v from ik.atur where k = 'ongkir'),
    'orders', o, 'admin', adm, 'login', me.id is not null,
    'user', case when me.id is null then null else
      jsonb_build_object('nama',me.nama,'hp',me.hp,'alamat',me.alamat,'gps',me.gps) end);
end $$;

create or replace function public.ik_api(d jsonb, p_token text) returns jsonb
language plpgsql security definer set search_path = ik, extensions, public as $$
declare
  a text := d->>'a'; me ik.pembeli; u ik.pembeli; adm boolean;
  v_hp text := regexp_replace(regexp_replace(coalesce(d->>'hp',''),'\D','','g'),'^62','0');
  v_nama text; v_al text; v_gps text; galat text; sendiri boolean;
  o jsonb; it jsonb; items jsonb := '[]'; total bigint := 0; pr ik.produk; i int; q int;
  s jsonb; km float8; v_slot text; v_id bigint; no text; data jsonb; k text; f jsonb; p jsonb; g text;
  status text[] := array['Menunggu konfirmasi','Sedang dikemas','Sedang diantar','Selesai','Dibatalkan'];
begin
  if p_token is null or p_token !~ '^[a-f0-9]{32}$' then return jsonb_build_object('pesan','Sesi tidak sah.'); end if;
  select * into me from ik.pembeli where token = p_token;
  adm := coalesce(me.level = 'admin', false);

  if a = 'daftar' then
    v_nama := left(trim(coalesce(d->>'nama','')),80); v_al := left(trim(coalesce(d->>'alamat','')),300);
    v_gps := left(trim(coalesce(d->>'gps','')),255);
    if v_nama = '' or length(v_hp) not between 9 and 15 then return jsonb_build_object('pesan','Isi nama dan nomor HP yang benar.'); end if;
    if v_al = '' then return jsonb_build_object('pesan','Alamat belum terisi.'); end if;
    if v_gps <> '' and v_gps not like 'https://%' then return jsonb_build_object('pesan','Tautan lokasi harus diawali https://'); end if;
    sendiri := coalesce(me.hp = v_hp, false);
    if sendiri then
      update ik.pembeli set nama = v_nama, alamat = v_al, gps = v_gps where id = me.id;
      return ik.masuk_(me.id, false);
    end if;
    if exists(select 1 from ik.pembeli where hp = v_hp) then return jsonb_build_object('pesan','Nomor sudah terdaftar. Pilih Masuk.'); end if;
    if exists(select 1 from ik.admin where hp = v_hp) then
      galat := ik.cek_pin(v_hp, d->>'pin');
      if galat is not null then return jsonb_build_object('pesan',galat); end if;
    end if;
    insert into ik.pembeli(hp,nama,alamat,gps) values(v_hp,v_nama,v_al,v_gps) returning id into v_id;
    return ik.masuk_(v_id, true);

  elsif a = 'masuk' then
    select * into u from ik.pembeli where hp = v_hp;
    if not found then return jsonb_build_object('pesan','Nomor belum terdaftar. Pilih Daftar.'); end if;
    if exists(select 1 from ik.admin where hp = v_hp) then
      galat := ik.cek_pin(v_hp, d->>'pin');
      if galat is not null then return jsonb_build_object('pesan',galat); end if;
    end if;
    return ik.masuk_(u.id, true);

  elsif a = 'keluar' then
    if me.id is not null then
      update ik.riwayat_login set keluar = now() where pembeli_id = me.id and keluar is null;
      if adm then update ik.pembeli set token = null where id = me.id; end if;
    end if;
    return '{}';

  elsif a = 'pesan' then
    if me.id is null then return jsonb_build_object('pesan','Silakan masuk dulu.'); end if;
    o := coalesce(d->'order','{}');
    for it in select * from jsonb_array_elements(coalesce(o->'items','[]')) limit 100 loop
      i := (it->>0)::int; q := (it->>1)::int;
      select * into pr from ik.produk where nomor = i;
      if found and pr.tersedia <> 0 and q between 1 and 999 then
        items := items || jsonb_build_array(jsonb_build_array(i,q,pr.harga)); total := total + pr.harga::bigint * q;
      end if;
    end loop;
    v_nama := left(trim(coalesce(o->>'nama','')),80); v_al := left(trim(coalesce(o->>'alamat','')),300);
    if items = '[]'::jsonb or v_nama = '' or v_al = '' then return jsonb_build_object('pesan','Pesanan belum lengkap.'); end if;
    select v into s from ik.atur where atur.k = 'ongkir';
    v_slot := coalesce(o->>'slot','');
    v_gps := case when coalesce(d->>'gps','') like 'https://%' then left(d->>'gps',255) else '' end;
    if v_slot not like 'Jemput%' and not (s->>'free')::boolean then
      km := ik.jarak(s->>'toko', d->>'gps');
      if km is not null then total := total + round(km * (s->>'rate')::int); end if;
    end if;
    insert into ik.pesanan(token) values(p_token) returning id into v_id;
    no := 'IK-' || (1000 + v_id);
    data := jsonb_build_object('no',no,
      'at', to_char(now() at time zone 'Asia/Jakarta','FMDD') || ' ' ||
        (array['Jan','Feb','Mar','Apr','Mei','Jun','Jul','Agu','Sep','Okt','Nov','Des'])[extract(month from now() at time zone 'Asia/Jakarta')::int]
        || ' ' || to_char(now() at time zone 'Asia/Jakarta','YYYY, HH24.MI'),
      'items',items,'total',total,
      'slot', case when v_slot ~ '^(Sore 15:00|Jemput (0[89]|1[0-7]):00)$' then v_slot else 'Pagi 09:00' end,
      'st',status[1],'nama',v_nama,'hp',me.hp,'alamat',v_al,'gps',v_gps);
    execute 'update ik.pesanan set data = $1 where id = $2' using data, v_id;
    return jsonb_build_object('no',no);
  end if;

  if not adm then return jsonb_build_object('pesan','Khusus admin.'); end if;

  if a = 'akun' then
    return jsonb_build_object('akun', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', b.id, 'nama', b.nama, 'hp', b.hp, 'alamat', b.alamat, 'level', b.level, 'saya', b.id = me.id,
        'daftar', to_char(b.dibuat at time zone 'Asia/Jakarta','DD-MM-YYYY'),
        'login', (select to_char(max(r.masuk) at time zone 'Asia/Jakarta','DD-MM-YYYY HH24:MI')
                    from ik.riwayat_login r where r.pembeli_id = b.id),
        'pesanan', (select count(*) from ik.pesanan p2 where p2.data->>'hp' = b.hp)
      ) order by b.id desc), '[]') from ik.pembeli b));
  elsif a = 'level' then
    select * into u from ik.pembeli where id = (d->>'id')::bigint;
    if not found then return jsonb_build_object('pesan','Akun tidak ditemukan.'); end if;
    if u.id = me.id then return jsonb_build_object('pesan','Level akun sendiri tidak bisa diubah.'); end if;
    if d->>'level' = 'admin' then
      if coalesce(d->>'pin','') !~ '^\d{6}$' then return jsonb_build_object('pesan','PIN admin harus 6 angka.'); end if;
      perform ik.atur_admin(u.hp, d->>'pin');
    elsif d->>'level' = 'user' then
      delete from ik.admin where hp = u.hp;
      update ik.pembeli set level = 'user', token = null where id = u.id;
    else
      return jsonb_build_object('pesan','Level tidak dikenal.');
    end if;
    return '{}';
  end if;

  if a = 'status' then
    if not coalesce(d->>'st' = any(status), false) then return jsonb_build_object('pesan','Status tidak dikenal.'); end if;
    update ik.pesanan set data = jsonb_set(pesanan.data,'{st}',d->'st') where pesanan.data->>'no' = d->>'no';
  elsif a = 'produk' then
    data := d->'data';
    for i in 0..jsonb_array_length(data->'P')-1 loop
      p := data->'P'->i; f := coalesce(data->'INFO'->i,'[]'); g := coalesce(data->'I'->>i,'');
      if not (g ~ '^img/[A-Za-z0-9_/-]+\.(jpg|jpeg|png|webp)$'
         or (g ~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$' and length(g) < 500000)) then g := 'img/logo.png'; end if;
      insert into ik.produk(nomor,nama,harga,diskon,tersedia,jenis,ukuran,isi,deskripsi,gambar)
      values(i, left(translate(coalesce(p->>0,''),'<>"&`',''),80),
        greatest(0, coalesce((p->>1)::numeric,0))::int, least(90, greatest(0, coalesce((p->>2)::numeric,0)))::int,
        case when p->>3 = '0' then 0 else 1 end,
        left(translate(coalesce(f->>0, p->>0, '-'),'<>"&`',''),80), left(translate(coalesce(f->>1,'-'),'<>"&`',''),40),
        left(translate(coalesce(f->>2,'-'),'<>"&`',''),40), left(translate(coalesce(data->'D'->>i,''),'<>"&`',''),1000), g)
      on conflict (nomor) do update set nama=excluded.nama, harga=excluded.harga, diskon=excluded.diskon,
        tersedia=excluded.tersedia, jenis=excluded.jenis, ukuran=excluded.ukuran, isi=excluded.isi,
        deskripsi=excluded.deskripsi, gambar=excluded.gambar;
    end loop;
  elsif a = 'ongkir' then
    update ik.atur set v = jsonb_build_object('rate', greatest(0, coalesce((d->'data'->>'rate')::numeric,0))::int,
      'free', coalesce((d->'data'->>'free')::boolean,false), 'toko', d->'data'->>'toko') where atur.k = 'ongkir';
  else
    return jsonb_build_object('pesan','Perintah tidak dikenal.');
  end if;
  return '{}';
end $$;

-- Hak akses: hanya dua fungsi di bawah yang boleh dipanggil situs
revoke all on all functions in schema ik from public;
revoke all on function public.ik_data(text) from public;
revoke all on function public.ik_api(jsonb,text) from public;
grant execute on function public.ik_data(text) to anon, authenticated;
grant execute on function public.ik_api(jsonb,text) to anon, authenticated;
