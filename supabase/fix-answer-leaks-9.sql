-- Trivia Round — answer leaks, batch 9. One-off; not part of the run order.
--
-- The circular ones are thick here: "Which island was the site of the Battle
-- of Mactan?" answered by Mactan Island, "Which bamboo instrument is a flute
-- played with the nose?" answered by Nose flute, "Which ABS-CBN film arm is
-- also known as Star Cinema?" answered by Star Cinema. A question that
-- contains its own answer as a definition is not a question.
--
-- The Statue of Liberty had a third copy here (4079, 5305, 5750), and the WHO
-- a fourth (267, 1057, 2931, 5712). Each is pointed somewhere of its own.

update public.questions set prompt =
  'Which of the big five game animals of the savanna is the largest living land animal?'
 where id = 5419;

update public.questions set prompt =
  'Which Philippine island was the site of the 1521 battle where Magellan was killed?'
 where id = 5477;

update public.questions set prompt =
  'Which Philippine league turned professional in 2021 as the country''s top women''s competition?'
 where id = 5496;

update public.questions set prompt =
  'Which Philippine bamboo instrument of the Kalinga is blown with the breath from one nostril?'
 where id = 5502;

update public.questions set prompt =
  'Which exchange is the largest in the world by market capitalisation?'
 where id = 5625;

update public.questions set prompt =
  'Which tax is charged on the price of goods and services and paid by consumers at purchase?'
 where id = 5632;

update public.questions set prompt =
  'Which Filipino brewer produces Red Horse and San Mig Light?'
 where id = 5635;

update public.questions set prompt =
  'Established after World War I to keep the peace but unable to prevent the next war, which body was the UN''s predecessor?'
 where id = 5640;

update public.questions set prompt =
  'Which scheme, started in 2008, gives Philippine families cash for keeping children in school and attending health checkups?'
 where id = 5659;

update public.questions set prompt =
  'Which term describes a network of physical devices such as thermostats, cars and wearables that connect and share data online?'
 where id = 5668;

update public.questions set prompt =
  'Which Philippine program, started in 2017, puts public Wi-Fi in schools and plazas at no charge?'
 where id = 5677;

update public.questions set prompt =
  'Which Chinese text of about the first century includes methods for solving systems of equations?'
 where id = 5698;

update public.questions set prompt =
  'Which infection is treated with a six-month course of antibiotics including rifampicin and isoniazid?'
 where id = 5704;

update public.questions set prompt =
  'Which figure counts a person''s pulse per minute while they are at rest?'
 where id = 5705;

update public.questions set prompt =
  'Which UN specialised agency, founded in 1948, is based in Geneva and runs global vaccination campaigns?'
 where id = 5712;

update public.questions set prompt =
  'Which Philippine tradition from San Fernando, Pampanga, lights huge star lanterns in Christmas contests?'
 where id = 5728;

update public.questions set prompt =
  'Completed in 1889 for the World''s Fair, which wrought-iron lattice structure on the Champ de Mars was almost dismantled after 20 years?'
 where id = 5739;

update public.questions set prompt =
  'Opened in 1997 and designed by Frank Gehry, which titanium-clad gallery sparked a wave of art-led urban regeneration?'
 where id = 5741;

update public.questions set prompt =
  'Designed by Gustave Eiffel''s company and unveiled in 1886, which hollow copper figure of a robed woman holding a torch stands in New York Harbor?'
 where id = 5750;

update public.questions set prompt =
  'Directed by Peter Jackson and released in 2001, which film opens a trilogy and follows nine companions setting out from Rivendell?'
 where id = 5768;

update public.questions set prompt =
  'Which 1953 absurdist drama by Samuel Beckett has two men pass the time for someone who never comes?'
 where id = 5779;

update public.questions set prompt =
  'Which book, first published in 1947, records a teenager''s two years hidden from the Nazis in Amsterdam?'
 where id = 5786;

update public.questions set prompt =
  'Visited by many divers and located in the Sulu Sea, which Philippine marine park is a UNESCO World Heritage Site?'
 where id = 5790;

update public.questions set prompt =
  'Which Central Luzon province borders Mount Pinatubo and is known for its 1991 eruption?'
 where id = 5792;

update public.questions set prompt =
  'Which Philippine island chain in the far south lies between Mindanao and Borneo?'
 where id = 5794;

update public.questions set prompt =
  'Founded in 1894 by Pierre de Coubertin, which body organises the Summer and Winter Games?'
 where id = 5801;

update public.questions set prompt =
  'Which institution, based in Frankfurt, issues the euro and sets its interest rates?'
 where id = 5815;

update public.questions set prompt =
  'Proposed by the Treaty of Maastricht in 1992, which bloc uses a flag of twelve gold stars on blue?'
 where id = 5834;

update public.questions set prompt =
  'In which Nora Aunor film does she declare that there are no miracles?'
 where id = 5888;

update public.questions set prompt =
  'Which floppy, bent-wrist gesture became Maine Mendoza''s trademark in her 2015 Dubsmash days?'
 where id = 5955;

update public.questions set prompt =
  'Which ABS-CBN film arm produced One More Chance and Hello, Love, Goodbye?'
 where id = 5958;

update public.questions set prompt =
  'Which 1998 epic starring Cesar Montano recounts the life of the national hero?'
 where id = 5967;

update public.questions set prompt =
  'Which actor, nicknamed DJ, is Rommel''s son and Robin''s nephew in a famous acting family?'
 where id = 5975;

update public.questions set prompt =
  'Which Filipino fast-food mascot is a smiling bee in a chef''s hat and red blazer?'
 where id = 5977;

update public.questions set prompt =
  'Which Filipino variety contest crowned Jovit Baldivino its first grand winner in 2010?'
 where id = 6018;

update public.questions set prompt =
  'Which film won Best Picture at the 2014 Metro Manila Film Festival with Robin Padilla as the Katipunan''s founder?'
 where id = 6048;

update public.questions set prompt =
  'Which royal-sounding nickname was given to Kris Aquino, who hosted talk shows and fronted many endorsements?'
 where id = 6049;

update public.questions set prompt =
  'Which 2014 romance starring Piolo Pascual and Toni Gonzaga reunites exes in a Vietnamese city?'
 where id = 6089;

select count(*) as rewritten
from public.questions
where id in (5419, 5477, 5496, 5502, 5625, 5632, 5635, 5640, 5659, 5668, 5677,
             5698, 5704, 5705, 5712, 5728, 5739, 5741, 5750, 5768, 5779, 5786,
             5790, 5792, 5794, 5801, 5815, 5834, 5888, 5955, 5958, 5967, 5975,
             5977, 6018, 6048, 6049, 6089)
  and updated_at > created_at;
