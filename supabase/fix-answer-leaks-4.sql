-- Trivia Round — answer leaks, batch 4. One-off; not part of the run order.
--
-- 4612 is here a second time: batch 3 took "Globe" out of the prompt but left
-- "telecom", which is still only in the right option. A prompt can leak more
-- than one word, and fixing the obvious one does not always clear it — which
-- is why the audit is re-run after every batch rather than trusted once.
--
-- 5917 and 6206 were near-duplicates of 3634 and 6162 once those were fixed,
-- so each is pointed at something the other does not ask.

update public.questions set prompt =
  'Who heads the smallest unit of local government in the Philippines?'
 where id = 4370;

update public.questions set prompt =
  'Which Philippine mobile network is owned by the Ayala group?'
 where id = 4612;

update public.questions set prompt =
  'Which 1950 test judges whether a machine can hold a human-like conversation?'
 where id = 5818;

update public.questions set prompt =
  'Which 1946 electronic general-purpose computer, built at the University of Pennsylvania, weighed about 27 tonnes?'
 where id = 5819;

update public.questions set prompt =
  'Which orbiting observatory was launched in 1990 and had its blurred mirror corrected in 1993?'
 where id = 5823;

update public.questions set prompt =
  'Which 1967 song by Bob Thiele and George David Weiss became Louis Armstrong''s signature piece?'
 where id = 5828;

update public.questions set prompt =
  'Which 1984 teen film starring Aga Muhlach, Herbert Bautista and William Martinez gave Filipino slang a word for youngsters?'
 where id = 5885;

update public.questions set prompt =
  'Which 2004 GMA fantasy series about winged bird-people starred Richard Gutierrez and Angel Locsin?'
 where id = 5897;

update public.questions set prompt =
  'Which long-running ABS-CBN fantasy anthology told a new story of children and magic each week?'
 where id = 5905;

update public.questions set prompt =
  'Which long-running ABS-CBN comedy show cast child actors in sketch comedy?'
 where id = 5906;

update public.questions set prompt =
  'Which GMA news magazine is known for its human-interest stories and food features?'
 where id = 5917;

update public.questions set prompt =
  'Which GMA artist management arm handles Alden Richards and Barbie Forteza?'
 where id = 5961;

update public.questions set prompt =
  'Which 2023 GMA live-action series remade a 1977 giant-robot anime, starring Miguel Tanfelix?'
 where id = 5970;

update public.questions set prompt =
  'Which Jollibee dessert is a fried turnover filled with sweet tropical fruit?'
 where id = 5978;

update public.questions set prompt =
  'Which Filipino fast food chain, known for grilled chicken and unlimited rice, was bought by Jollibee in 2010?'
 where id = 5980;

update public.questions set prompt =
  'Which Eat Bulaga special on 24 October 2015 drew the show''s highest rating of 50.8 percent?'
 where id = 6027;

update public.questions set prompt =
  'Which Manila radio station runs a mobile stage bus for live performances by guests?'
 where id = 6106;

update public.questions set prompt =
  'Which TV host and actor is the son of Vilma Santos and hosts Minute to Win It?'
 where id = 6120;

update public.questions set prompt =
  'Which 2010 remake gave Kathryn Bernardo her breakthrough role opposite Julia Montes?'
 where id = 6162;

update public.questions set prompt =
  'Which Ben&Ben song is the theme of the 2023 film Rewind?'
 where id = 6181;

update public.questions set prompt =
  'Which 1980s sitcom inspired the later ABS-CBN children''s sketch show?'
 where id = 6205;

update public.questions set prompt =
  'Which Goin'' Bulilit alumna starred opposite Kathryn Bernardo in the 2010 Mara Clara?'
 where id = 6206;

update public.questions set prompt =
  'Which Jollibee product is a sweet Filipino-style pasta with beef sauce, hot dog and ham?'
 where id = 6207;

update public.questions set prompt =
  'Which weekday show did Kris Aquino co-host with a fellow broadcaster from 2002 to 2004?'
 where id = 6247;

update public.questions set prompt =
  'Which law firm do Jimmy and Kim fight against in Better Call Saul?'
 where id = 6406;

update public.questions set prompt =
  'What is the name of the beet farm and bed-and-breakfast Dwight runs in The Office US?'
 where id = 6410;

update public.questions set prompt =
  'Which bar, owned by a grumpy bartender, is Homer Simpson''s favourite drinking spot?'
 where id = 6459;

update public.questions set prompt =
  'Which diner do Jerry, George, Elaine and Kramer meet in on Seinfeld?'
 where id = 6466;

update public.questions set prompt =
  'Which show by Eugene Levy and Dan Levy follows a wealthy family who lose their fortune and move to a town they once bought as a joke?'
 where id = 6530;

update public.questions set prompt =
  'Which 2007 YouTube video of two English brothers became one of the platform''s most-watched early clips?'
 where id = 6628;

update public.questions set prompt =
  'Which four-member girl group from the agency RBW is known for powerful vocals and the 2019 hit Hip?'
 where id = 6734;

update public.questions set prompt =
  'Which 1996 Disney film based on a Victor Hugo novel follows the bell-ringer Quasimodo?'
 where id = 6852;

update public.questions set prompt =
  'Which 2012 Disney animated film follows an arcade game villain who wants to be a hero?'
 where id = 6877;

update public.questions set prompt =
  'Which Star Wars series of 2022 stars Diego Luna as a rebel spy?'
 where id = 6884;

update public.questions set prompt =
  'Which Disney Channel sitcom starred a teenager who has psychic visions of the future?'
 where id = 6888;

update public.questions set prompt =
  'Which Italian queen gave her name to the pizza whose colours match the national flag?'
 where id = 6935;

update public.questions set prompt =
  'Which Arthur Miller play follows Willy Loman, whose American dream falls apart?'
 where id = 6949;

update public.questions set prompt =
  'Which sprawling palace complex in Beijing was home to the Ming and Qing emperors?'
 where id = 7003;

update public.questions set prompt =
  'Which Italian supercar maker started out building tractors before its founder turned to sports cars in 1963?'
 where id = 7009;

update public.questions set prompt =
  'Which California university, founded in 1885 by a railroad magnate in memory of his son, sits near Palo Alto?'
 where id = 7075;

select count(*) as rewritten
from public.questions
where id in (4370, 4612, 5818, 5819, 5823, 5828, 5885, 5897, 5905, 5906, 5917,
             5961, 5970, 5978, 5980, 6027, 6106, 6120, 6162, 6181, 6205, 6206,
             6207, 6247, 6406, 6410, 6459, 6466, 6530, 6628, 6734, 6852, 6877,
             6884, 6888, 6935, 6949, 7003, 7009, 7075)
  and updated_at > created_at;
