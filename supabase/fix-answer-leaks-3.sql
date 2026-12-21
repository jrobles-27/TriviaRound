-- Trivia Round — answer leaks, batch 3. One-off; not part of the run order.
--
-- A tic runs through this batch: a prompt that describes the thing properly
-- and then adds "and is called X" or "named X" at the end. Those come apart
-- cleanly — the question was already complete before the clause that ruined
-- it.
--
-- Three were wrong as well as leaky and are corrected here:
--   4995  the San Juanico Strait separates Samar from Leyte, not "Samar and
--         Leyte from Luzon".
--   5280  called umami one of "the four basic tastes"; there are five.
--   5347  near-duplicate of 472 once both are fixed, so it is pointed at the
--         fall of the peninsula rather than the march itself.

update public.questions set prompt =
  'Which language of northern Spain and southwestern France is unrelated to any other language family?'
 where id = 4219;

update public.questions set prompt =
  'What is the capital of the province at the southern tip of Luzon, next to Albay?'
 where id = 4439;

update public.questions set prompt =
  'What is the capital of the northernmost province of the Caraga region?'
 where id = 4444;

update public.questions set prompt =
  'Which film follows a clownfish searching the ocean for his lost son?'
 where id = 4551;

update public.questions set prompt =
  'Which film won Best Picture for 2016 after La La Land was announced by mistake?'
 where id = 4567;

update public.questions set prompt =
  'Which Spanish Netflix show follows robbers occupying the Royal Mint?'
 where id = 4582;

update public.questions set prompt =
  'Which Indian conglomerate runs the country''s largest steelmaker and owns Tetley tea?'
 where id = 4607;

update public.questions set prompt =
  'Which Philippine telecom company is the Ayala group''s mobile network?'
 where id = 4612;

update public.questions set prompt =
  'Which charity designed the low-cost single-board computer used to teach programming?'
 where id = 4691;

update public.questions set prompt =
  'Which 1994 film follows Andy Dufresne, wrongly imprisoned and befriended by Red?'
 where id = 4922;

-- Was "separates the islands of Samar and Leyte from Luzon", which is not
-- where the strait is.
update public.questions set prompt =
  'Which strait separates Samar from Leyte and is crossed by the country''s longest bridge?'
 where id = 4995;

update public.questions set prompt =
  'Which Philippine national tree produces a hard reddish wood used for furniture?'
 where id = 5017;

update public.questions set prompt =
  'Which organisation in Los Banos, Laguna, developed the high-yield rice varieties grown across Asia?'
 where id = 5047;

update public.questions set prompt =
  'Which uprising against the British East India Company began among soldiers at Meerut?'
 where id = 5056;

update public.questions set prompt =
  'Which French fashion house is known for the little black dress and a perfume numbered five?'
 where id = 5135;

update public.questions set prompt =
  'Which country has hosted the Dakar Rally since 2020, after the race left South America?'
 where id = 5196;

update public.questions set prompt =
  'Which British royal house has ruled since 1917, when it dropped its German name?'
 where id = 5263;

-- Was "one of the four basic tastes"; there are five.
update public.questions set prompt =
  'Which basic taste is detected by receptors for glutamate?'
 where id = 5280;

update public.questions set prompt =
  'Which 1942 forced march of prisoners followed the fall of the peninsula guarding Manila Bay?'
 where id = 5347;

update public.questions set prompt =
  'Which type of government has a single person holding absolute power without legal limits?'
 where id = 5350;

update public.questions set prompt =
  'Which Scottish-born steel magnate gave away most of his fortune to libraries and education?'
 where id = 5361;

update public.questions set prompt =
  'Which Filipino noodle soup is served in broth with fried garlic and calamansi?'
 where id = 5485;

update public.questions set prompt =
  'Which Filipino street food is skewered chicken intestines grilled in a sweet sauce?'
 where id = 5489;

update public.questions set prompt =
  'Which PBA team has the largest fan base and the slogan Never Say Die?'
 where id = 5494;

update public.questions set prompt =
  'Which Philippine league is the top professional women''s volleyball competition?'
 where id = 5496;

update public.questions set prompt =
  'Which 2005 Filipino fantasy series is set in a realm guarded by four elemental sisters?'
 where id = 5508;

update public.questions set prompt =
  'Which vaccine did Edward Jenner create in 1796, the first ever made?'
 where id = 5543;

update public.questions set prompt =
  'Which fermented soy bean paste is a staple of Japanese cooking, used in soups and marinades?'
 where id = 5548;

update public.questions set prompt =
  'Which company dominates ride-hailing in China after buying out Uber''s business there?'
 where id = 5621;

update public.questions set prompt =
  'Which tactic has a legislator speak at great length to delay or block a vote?'
 where id = 5650;

update public.questions set prompt =
  'Which Philippine law of 2012 guarantees access to contraception and family planning services?'
 where id = 5655;

update public.questions set prompt =
  'Which Philippine law of 1960 lists the acts that make a public official criminally liable for dishonest dealings?'
 where id = 5656;

update public.questions set prompt =
  'Which constitutional body investigates and prosecutes complaints against Philippine public officials?'
 where id = 5657;

update public.questions set prompt =
  'Which Filipino vegetable is a bitter gourd eaten to help control blood sugar?'
 where id = 5710;

update public.questions set prompt =
  'Opened in 1997 and designed by Frank Gehry, which titanium-clad museum sparked a wave of art-led urban regeneration?'
 where id = 5741;

update public.questions set prompt =
  'Which word is the verb meaning to influence something, often confused with its noun counterpart?'
 where id = 5760;

update public.questions set prompt =
  'Which Filipino gesture of respect touches an elder''s hand to your forehead?'
 where id = 5763;

update public.questions set prompt =
  'Which George Orwell novella has the line all animals are equal but some are more equal than others?'
 where id = 5780;

update public.questions set prompt =
  'In which Cavite town did Aguinaldo declare Philippine independence in 1898?'
 where id = 5796;

update public.questions set prompt =
  'Which endurance event of swimming, cycling and running holds its world championship in Kona, Hawaii?'
 where id = 5800;

select count(*) as rewritten
from public.questions
where id in (4219, 4439, 4444, 4551, 4567, 4582, 4607, 4612, 4691, 4922, 4995,
             5017, 5047, 5056, 5135, 5196, 5263, 5280, 5347, 5350, 5361, 5485,
             5489, 5494, 5496, 5508, 5543, 5548, 5621, 5650, 5655, 5656, 5657,
             5710, 5741, 5760, 5763, 5780, 5796, 5800)
  and updated_at > created_at;
