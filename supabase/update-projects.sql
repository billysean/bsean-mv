-- =====================================================================
--  Food Truck Portfolio: update dishes and projects
--  Run in Supabase → SQL Editor. It replaces ALL projects (and their
--  screenshots/videos) with the list below, turns Mapo Tofu into
--  Data Infrastructure with a new recipe, and keeps orders untouched.
--  Runs as one transaction: if anything fails, nothing changes.
-- =====================================================================

begin;

-- ---------- Dishes ----------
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

commit;

-- Check the result:
select d.position, d.name, d.category, w.position as "#", w.title, w.description
  from public.foodtruck_dishes d
  left join public.foodtruck_works w on w.dish_id = d.id
 order by d.position, w.position;
