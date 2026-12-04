-- =====================================================================
--  Food Truck Portfolio: run this once in Supabase → SQL Editor
--  1. Orders: customers can leave an email, a WhatsApp number, or both
--  2. Your 7 projects (replaces the placeholder ones and their media)
--  3. Mapo Tofu becomes Data Infrastructure, with a new recipe
--  4. Your About me profile
--  Runs as one transaction: if anything fails, nothing changes.
--  Existing orders are kept.
-- =====================================================================

begin;

-- ---------- 1. Orders: email or WhatsApp ----------
alter table public.foodtruck_orders alter column email drop not null;
alter table public.foodtruck_orders add column if not exists whatsapp text;
alter table public.foodtruck_orders add column if not exists status text not null default 'new';

drop policy if exists "Public can place orders" on public.foodtruck_orders;
create policy "Public can place orders" on public.foodtruck_orders
  for insert to anon, authenticated
  with check (
    char_length(name)    between 1 and 200 and
    (email is not null or whatsapp is not null) and
    (email    is null or char_length(email)    between 3 and 320) and
    (whatsapp is null or whatsapp ~ '^\+[0-9]{8,15}$') and
    char_length(message) between 1 and 5000 and
    coalesce(array_length(dishes, 1), 0) <= 20
  );

-- Chef's Special stamp, picked per project in the admin panel
alter table public.foodtruck_works add column if not exists is_chefs_special boolean not null default false;

-- ---------- 2 & 3. Dishes ----------
update public.foodtruck_dishes set subtitle = 'Crispy, spicy, smashed — Web Apps',          category = 'Web App'             where name = 'Ayam Geprek';
update public.foodtruck_dishes set subtitle = 'Soft with a kick — Data Infrastructure',     category = 'Data Infrastructure' where name = 'Mapo Tofu';
update public.foodtruck_dishes set subtitle = 'Low & slow — AI & Automation',               category = 'AI & Automation'     where name = 'Brisket';

-- ---------- Mapo Tofu's recipe, now for Data Infrastructure (edit freely in the admin) ----------
delete from public.foodtruck_recipe_steps
 where dish_id = (select id from public.foodtruck_dishes where name = 'Mapo Tofu');

insert into public.foodtruck_recipe_steps (dish_id, position, cook, phase, text)
select d.id, s.position, s.cook, s.phase, s.text
  from public.foodtruck_dishes d,
       (values
         (1, 'Prepping the ingredients',   'Audit',                  'Inventory every tag, pixel, cookie, and data source, and map where each one sends data.'),
         (2, 'Heating the wok',            'Architecture',           'Design the tracking plan, data model, and consent rules (GDPR, CCPA, PDPA) the stack must follow.'),
         (3, 'Stir-frying with aromatics', 'Implementation',         'Set up tag management, consent, and the CDP, and connect every source to its destinations.'),
         (4, 'Simmering',                  'Validate & Monitor',     'Test every event and consent state, check data quality, and watch for new or broken tags.'),
         (5, 'Plating and serving',        'Activate & Hand Over',   'Unify profiles into one customer view, document the setup, and train the team to use it.')
       ) as s(position, cook, phase, text)
 where d.name = 'Mapo Tofu';

-- ---------- Projects ----------
-- Each one opens the dish's recipe card. Fill in the details later in Table Editor:
-- cs_role, cs_year, cs_description, tools (Ingredients), results (Chef's notes),
-- step_notes (one note per recipe step), url, and screenshots/videos in foodtruck_work_media.
delete from public.foodtruck_works;   -- also removes their screenshots/videos

insert into public.foodtruck_works (dish_id, position, title, description, has_case_study)
select d.id, w.position, w.title, w.description, true
  from public.foodtruck_dishes d
  join (values
         ('Ayam Geprek', 1, 'Operation Dashboard',                 'Live operations dashboard'),

         ('Mapo Tofu',   1, 'Compliance Setup with Cookie Pro',    'Cookie consent & privacy compliance'),
         ('Mapo Tofu',   2, 'Tag Manager Infrastructure',          'Tag management architecture'),
         ('Mapo Tofu',   3, 'Segment CDP, 360 View',               'Unified 360° customer view'),

         ('Brisket',     1, 'QA Agent',                            'AI agent for automated QA'),
         ('Brisket',     2, 'Custom Company-Specific MCP',         'MCP server for internal tools & data'),
         ('Brisket',     3, 'MMM Analysis',                        'Marketing mix modeling')
       ) as w(dish, position, title, description)
    on w.dish = d.name;


-- ---------- 4. About me ----------
insert into public.foodtruck_profile (id, name, role, bio, email, skills, links) values (
  1, 'Billy Sean TJ', 'Marketing Data & AI Operations',
  'I build the data kitchen behind marketing teams: tracking, customer data platforms, consent, and the AI tools that keep it all running. At Mindvalley I took Customer 360 and consent management from zero to full coverage, cut tracked events by 40% while raising data quality, and built AI workflows and custom MCP servers that cut tracking QA and deployment time by about 80%. I started as a backend and full-stack developer, so I can cook the whole dish, from the database to the dashboard.',
  'bsean@buildmomentum.xyz',
  array['Segment & Customer 360', 'Consent Management (GDPR, CCPA)', 'Google Tag Manager & Server-Side Tracking', 'GA4, Mixpanel & Amplitude', 'BigQuery & SQL', 'Hightouch & Braze', 'Tracking Plans & Data QA', 'AI Workflows & MCP Servers', 'NestJS & Microservices'],
  '[{"label": "LinkedIn", "url": "https://linkedin.com/in/billy-sean-tj-718363121"}]'
)
on conflict (id) do update set
  name = excluded.name, role = excluded.role, bio = excluded.bio,
  email = excluded.email, skills = excluded.skills, links = excluded.links;


commit;

-- Check the result:
select d.position, d.name, d.category, w.position as "#", w.title
  from public.foodtruck_dishes d
  left join public.foodtruck_works w on w.dish_id = d.id
 order by d.position, w.position;
