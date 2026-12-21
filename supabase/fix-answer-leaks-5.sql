-- Trivia Round — answer leaks, batch 5, clearing the high-confidence set.
-- One-off; not part of the run order.
--
-- Several here became near-duplicates of questions fixed in earlier batches
-- once both stopped naming their answer, so each is pointed at something the
-- other does not ask: 7477 at Desdemona rather than Iago, 7641 at the ending
-- rather than the setup, 7837 at the designer rather than the typeface.
--
-- Two were wrong as well as leaky:
--   7458  dated Florante at Laura to 1938; it is 1838.
--   7835  called the Eames Lounge Chair "a molded plastic chair"; it is
--         moulded plywood with leather.

update public.questions set prompt =
  'Which industrial process produces ammonia from nitrogen and hydrogen over an iron catalyst?'
 where id = 7100;

update public.questions set prompt =
  'Which 1965 observation predicted that the number of transistors on a chip would double roughly every two years?'
 where id = 7155;

update public.questions set prompt =
  'Which arrangement lets a small cog drive a large one to increase torque while reducing speed?'
 where id = 7170;

update public.questions set prompt =
  'Which rechargeable battery, used in phones and electric cars, moves ions between electrodes as it charges?'
 where id = 7175;

update public.questions set prompt =
  'Which city is the capital of Canada?'
 where id = 7414;

update public.questions set prompt =
  'Which 1897 Bram Stoker novel introduced a Transylvanian vampire count?'
 where id = 7448;

update public.questions set prompt =
  'Which F. Scott Fitzgerald novel follows a millionaire''s obsession with Daisy Buchanan on 1920s Long Island?'
 where id = 7449;

update public.questions set prompt =
  'Which memoir, written with Christina Lamb, recounts a Pakistani schoolgirl''s fight for girls'' education?'
 where id = 7453;

-- Was dated 1938 and named its own answer inside the question.
update public.questions set prompt =
  'Which Filipino poet wrote the 1838 long poem Florante at Laura?'
 where id = 7458;

update public.questions set prompt =
  'Which Filipino epic belongs to the Maranao people of Mindanao?'
 where id = 7459;

update public.questions set prompt =
  'Which Shakespeare play ends with Desdemona smothered in her bed?'
 where id = 7477;

update public.questions set prompt =
  'Which Galapagos reptile can live over 100 years and is the largest of its kind?'
 where id = 7489;

update public.questions set prompt =
  'Which Indonesian lizard is the heaviest in the world?'
 where id = 7490;

update public.questions set prompt =
  'Which German company produced the Motorwagen, the first practical automobile, in 1886?'
 where id = 7523;

update public.questions set prompt =
  'Which New York railway station opened in 1913 and has a ceiling mural of constellations?'
 where id = 7536;

update public.questions set prompt =
  'Which Italian automaker, founded in Turin in 1899, makes the 500 and belongs to Stellantis?'
 where id = 7541;

update public.questions set prompt =
  'Which Formula One street circuit winds past a harbour and through a tunnel in Monte Carlo?'
 where id = 7571;

update public.questions set prompt =
  'Which Philippine church organ is the only one in the world with pipes made from a woody grass?'
 where id = 7598;

update public.questions set prompt =
  'Which Spanish singer of Bailamos and Hero is the son of a famous balladeer?'
 where id = 7615;

update public.questions set prompt =
  'Which 1994 prison film ends with two friends reunited on a beach in Zihuatanejo?'
 where id = 7641;

update public.questions set prompt =
  'Which British comedy by John Cleese and Connie Booth is set in a badly run seaside hotel?'
 where id = 7662;

update public.questions set prompt =
  'Which 2016 Korean drama features an immortal who needs a human bride to end his curse?'
 where id = 7673;

update public.questions set prompt =
  'Which American talk show host became the first Black woman billionaire?'
 where id = 7676;

update public.questions set prompt =
  'Which SI unit of energy equals one newton-metre of work?'
 where id = 7736;

update public.questions set prompt =
  'Which particle accelerator near Geneva is the world''s most powerful?'
 where id = 7739;

update public.questions set prompt =
  'Which Filipino pasta sauce is made sweet with banana ketchup and studded with sliced hotdogs?'
 where id = 7792;

-- Was "a molded plastic chair"; it is moulded plywood and leather.
update public.questions set prompt =
  'Which rosewood-and-leather chair of 1956 is held in MoMA''s design collection?'
 where id = 7835;

update public.questions set prompt =
  'Which British designer created the typeface used across the London Underground?'
 where id = 7837;

update public.questions set prompt =
  'Which Swahili word means journey?'
 where id = 7854;

update public.questions set prompt =
  'Which people of the western Pyrenees speak a language with no known relatives?'
 where id = 7862;

update public.questions set prompt =
  'Which Korean alphabet was created in the 15th century by King Sejong?'
 where id = 7866;

update public.questions set prompt =
  'Which Japanese company, founded in 1918, sold goods under the brand National before renaming itself Panasonic?'
 where id = 7889;

update public.questions set prompt =
  'Which 1899-1902 conflict saw Britain fight two Afrikaner republics in South Africa?'
 where id = 7938;

update public.questions set prompt =
  'Which Egyptian pharaoh is associated with the Great Sphinx and the second pyramid at Giza?'
 where id = 7959;

update public.questions set prompt =
  'Which ancient civilisation built the cities of Mohenjo-daro and Harappa?'
 where id = 7962;

update public.questions set prompt =
  'Which ancient Andean people carved giant geoglyphs into the Peruvian desert?'
 where id = 7966;

update public.questions set prompt =
  'Which 1940 operation rescued over 330,000 Allied troops from beaches in France?'
 where id = 7974;

update public.questions set prompt =
  'Which 1803-1806 journey of discovery crossed the American West to the Pacific?'
 where id = 7988;

update public.questions set prompt =
  'Which Central American country is crossed by a canal linking the Atlantic and Pacific?'
 where id = 8056;

update public.questions set prompt =
  'Which Mexican colonial city is known for its colourful hillside houses and a museum of mummies?'
 where id = 8057;

update public.questions set prompt =
  'Which Serbian-American inventor developed alternating current systems and a famous high-voltage coil?'
 where id = 8085;

update public.questions set prompt =
  'Which Philippine ferry route is the main crossing from Luzon to Mindoro?'
 where id = 8128;

update public.questions set prompt =
  'Which three-wheeled taxi is the common short-distance ride in Indian cities?'
 where id = 8136;

update public.questions set prompt =
  'Which Chinese line, opened in 2004, links Pudong Airport to the city by magnetic levitation?'
 where id = 8143;

update public.questions set prompt =
  'Which 1942 film starring Humphrey Bogart and Ingrid Bergman is set in wartime Morocco?'
 where id = 8196;

update public.questions set prompt =
  'Which Philippine mountain goddess is a benevolent spirit said to help farmers?'
 where id = 8286;

select count(*) as rewritten
from public.questions
where id in (7100, 7155, 7170, 7175, 7414, 7448, 7449, 7453, 7458, 7459, 7477,
             7489, 7490, 7523, 7536, 7541, 7571, 7598, 7615, 7641, 7662, 7673,
             7676, 7736, 7739, 7792, 7835, 7837, 7854, 7862, 7866, 7889, 7938,
             7959, 7962, 7966, 7974, 7988, 8056, 8057, 8085, 8128, 8136, 8143,
             8196, 8286)
  and updated_at > created_at;
