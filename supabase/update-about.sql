-- Food Truck Portfolio: update the About me card (menu board).
-- Run in Supabase → SQL Editor, or edit the same fields later in admin.html → About me.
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

select name, role, email, skills from public.foodtruck_profile;
