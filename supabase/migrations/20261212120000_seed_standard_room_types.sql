-- Remove legacy glamping units seeded by early migrations.
DELETE FROM public.units WHERE unit_name ILIKE 'Glamping%';
DELETE FROM public.resort_ops_units WHERE name ILIKE 'Glamping%';

-- Seed standard resort room types for onboarding selection.
-- Properties can delete types they do not use in Admin -> Room Setup.

INSERT INTO public.room_types (name, base_rate)
SELECT v.name, 0
FROM (VALUES
  ('Single Room'),
  ('Double Room'),
  ('Twin Room'),
  ('Triple / Quad Room'),
  ('King / Queen Room'),
  ('Deluxe Room'),
  ('Studio'),
  ('Suite'),
  ('Junior Suite'),
  ('Connecting / Adjoining Rooms'),
  ('Villa'),
  ('Bungalow or Cottage'),
  ('Cabana'),
  ('Penthouse')
) AS v(name)
WHERE NOT EXISTS (
  SELECT 1 FROM public.room_types rt WHERE rt.name = v.name
);
