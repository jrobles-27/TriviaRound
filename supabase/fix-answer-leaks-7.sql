-- Trivia Round — answer leaks, batch 7. One-off; not part of the run order.
--
-- 469 and 2443 are second passes on batch 6's own rewrites: taking "Rizal"
-- out of one left "park", and taking "stained" out of the other left
-- "coloured". A prompt can hide more than one giveaway, and the one you
-- notice first is not always the only one.
--
-- Four more near-duplicate pairs are split here. The Philippine election
-- commission, the WTO and the WHO each had two questions asking the same
-- thing in different words; now each asks something of its own.

update public.questions set prompt =
  'Which Manila open space marks the site where the national hero was executed?'
 where id = 469;

update public.questions set prompt =
  'Which material is tinted with metal oxides to make traditional church windows?'
 where id = 2443;

update public.questions set prompt =
  'Which Madrid gallery houses Las Meninas?'
 where id = 2481;

update public.questions set prompt =
  'Which New York gallery holds The Starry Night?'
 where id = 2482;

update public.questions set prompt =
  'Which kind of computer storage keeps data when power is off?'
 where id = 2542;

update public.questions set prompt =
  'Which kind of car is powered by batteries instead of a combustion engine?'
 where id = 2549;

update public.questions set prompt =
  'What is the bank that sets interest rates for the eurozone called?'
 where id = 2575;

update public.questions set prompt =
  'What is the Philippines'' only share market called?'
 where id = 2578;

update public.questions set prompt =
  'Which exchange on Wall Street is famous for its opening bell?'
 where id = 2579;

update public.questions set prompt =
  'Which term describes the smallest version of a product that can be tested with users?'
 where id = 2613;

update public.questions set prompt =
  'Which company was founded by two brothers who made a cartoon mouse famous?'
 where id = 2624;

update public.questions set prompt =
  'Which company''s founder brought the moving assembly line to car making?'
 where id = 2625;

update public.questions set prompt =
  'Which company was founded by a former Alfa Romeo racing manager in Maranello?'
 where id = 2629;

update public.questions set prompt =
  'Which Philippine company owns Chowking, Greenwich and Mang Inasal?'
 where id = 2630;

update public.questions set prompt =
  'Which Philippine low-cost airline is the Gokongwei group''s carrier?'
 where id = 2633;

update public.questions set prompt =
  'Which business term describes what lets a company outperform its rivals?'
 where id = 2638;

update public.questions set prompt =
  'Which strategy launches a product high and lowers it as demand is met?'
 where id = 2644;

update public.questions set prompt =
  'Which disease is caused by a Mycobacterium that mainly attacks the lungs?'
 where id = 2712;

update public.questions set prompt =
  'Which type of exercise builds muscle using resistance?'
 where id = 2732;

update public.questions set prompt =
  'Which French mathematician gives his name, in the West, to the triangle of binomial coefficients?'
 where id = 2824;

update public.questions set prompt =
  'What is the set of counting integers 1, 2, 3 and so on called?'
 where id = 2844;

update public.questions set prompt =
  'Which puzzle has rotating layers and six coloured faces?'
 where id = 2872;

update public.questions set prompt =
  'Which Philippine body proclaims the winners of a national vote?'
 where id = 2913;

update public.questions set prompt =
  'Which Geneva body hears disputes between countries over tariffs?'
 where id = 2929;

update public.questions set prompt =
  'Which UN agency publishes the International Classification of Diseases?'
 where id = 2931;

update public.questions set prompt =
  'Which political system allows only one legal political organisation?'
 where id = 2939;

update public.questions set prompt =
  'Which long poem by Francisco Balagtas is set in Albania?'
 where id = 2954;

update public.questions set prompt =
  'Which Philippine peak rises from an island in the middle of a lake?'
 where id = 2988;

update public.questions set prompt =
  'Which professional sports league, founded in 1975, was the first of its kind in Asia?'
 where id = 3023;

update public.questions set prompt =
  'Which 2015 Filipino film follows a hot-tempered general of the Philippine-American War?'
 where id = 3056;

update public.questions set prompt =
  'Which film features an island where cloned dinosaurs escape?'
 where id = 3176;

update public.questions set prompt =
  'Which long-running ITV series starred David Suchet as a Belgian detective?'
 where id = 3182;

update public.questions set prompt =
  'Which TV series follows a girl called Eleven in the town of Hawkins?'
 where id = 3186;

update public.questions set prompt =
  'Which Tchaikovsky ballet features a princess cursed to take bird form by day?'
 where id = 3289;

update public.questions set prompt =
  'Which basketball player won four NBA titles and is nicknamed King?'
 where id = 3357;

update public.questions set prompt =
  'Which athletics event clears a high bar with the help of a flexible fibreglass rod?'
 where id = 3412;

update public.questions set prompt =
  'Which sailing contest circles the globe every three years?'
 where id = 3422;

update public.questions set prompt =
  'Which endurance race in France runs for a full day and night?'
 where id = 3426;

update public.questions set prompt =
  'Which machine at CERN collides protons?'
 where id = 3543;

update public.questions set prompt =
  'What is a tropical cyclone in the northwest Pacific called?'
 where id = 3565;

update public.questions set prompt =
  'What is a tropical cyclone in the Atlantic called?'
 where id = 3566;

update public.questions set prompt =
  'Which monument in Luneta holds the remains of the national hero?'
 where id = 3617;

update public.questions set prompt =
  'Which monument in Caloocan honours the Katipunan''s founder?'
 where id = 3618;

update public.questions set prompt =
  'Which Filipino teleserye follows a heroine who swallows a magic stone to transform?'
 where id = 3636;

update public.questions set prompt =
  'Which Philippine film company was founded by Lily Monteverde?'
 where id = 3642;

update public.questions set prompt =
  'Which Philippine film award is the country''s oldest, first given in 1953?'
 where id = 3645;

update public.questions set prompt =
  'What is the fatty body layer that insulates and stores energy called?'
 where id = 3854;

update public.questions set prompt =
  'Which engineer designed the iron tower built for the 1889 Paris Exposition?'
 where id = 3933;

update public.questions set prompt =
  'Which Kuala Lumpur skyscrapers were the world''s tallest twin buildings?'
 where id = 3942;

update public.questions set prompt =
  'Which is the largest crewed outpost orbiting Earth?'
 where id = 3952;

update public.questions set prompt =
  'Which Bronze Age culture built the city of Mohenjo-daro?'
 where id = 3993;

-- A currency named after the place that issues it cannot be asked for without
-- naming the place. Same shape as the capital-city questions in batch 6.
insert into public.question_leak_ok (question_id, note, prompt_seen)
select q.id, v.note, q.prompt
from (values
  (2675, 'A currency named after its country; the prompt must name it.'),
  (2676, 'A currency named after its country; the prompt must name it.'),
  (2677, 'A currency named after its territory; the prompt must name it.'),
  (2678, 'A currency named after its territory; the prompt must name it.')
) as v(id, note)
join public.questions q on q.id = v.id
on conflict (question_id) do update
  set note = excluded.note, prompt_seen = excluded.prompt_seen, reviewed_at = now();

select (select count(*) from public.question_leak_ok) as accepted;
