-- Trivia Round — answer leaks, batch 2. One-off; not part of the run order.
-- See fix-answer-leaks-1.sql for why these are rewritten rather than reoptioned.
--
-- Two of these were wrong as well as leaky and are corrected here:
--   3169  Marilyn Monroe's character in Some Like It Hot is Sugar Kane, not
--         "Marilyn" — the prompt named the actress and asked who she was.
--   3389  asked which art "uses capoeira-like moves", answer Capoeira.

update public.questions set prompt =
  'Which couple designed the moulded plywood lounge chair and ottoman for Herman Miller in 1956?'
 where id = 2489;

update public.questions set prompt =
  'Which 1960s fashion trend was popularised by Mary Quant?'
 where id = 2497;

update public.questions set prompt =
  'Which fabric is spun from the coat of a long-haired rabbit breed?'
 where id = 2503;

update public.questions set prompt =
  'Which Eric Ries book popularised the build-measure-learn loop and the minimum viable product?'
 where id = 2614;

update public.questions set prompt =
  'Which Japanese carmaker also builds more motorcycles than anyone else in the world?'
 where id = 2626;

update public.questions set prompt =
  'Which concept groups product, price, place and promotion as the four Ps?'
 where id = 2642;

update public.questions set prompt =
  'Which formula gives the roots of ax^2 + bx + c = 0?'
 where id = 2856;

update public.questions set prompt =
  'Which Philippine law governs how organisations may collect and store personal information?'
 where id = 2911;

update public.questions set prompt =
  'Which 1948 US programme funded the rebuilding of Western Europe?'
 where id = 2937;

update public.questions set prompt =
  'Which Spanish trade ships crossed the Pacific to Acapulco for 250 years?'
 where id = 2973;

update public.questions set prompt =
  'Which Philippine musical is built on the hits of a 1990s band and set in a flooded barangay?'
 where id = 3053;

-- Was "Which actress played Marilyn in Some Like It Hot?" — the character is
-- Sugar Kane, so the old prompt both gave the answer and got it wrong.
update public.questions set prompt =
  'Which actress played Sugar Kane in Some Like It Hot?'
 where id = 3169;

update public.questions set prompt =
  'Which TV series follows a starship stranded in the Delta Quadrant under Captain Janeway?'
 where id = 3180;

update public.questions set prompt =
  'Which TV series features a rumpled Los Angeles detective in a beige raincoat?'
 where id = 3181;

update public.questions set prompt =
  'Which TV series follows the Crawley family and their servants in a Yorkshire country house?'
 where id = 3188;

update public.questions set prompt =
  'Which Japanese anime follows a ninja with a nine-tailed fox sealed inside him?'
 where id = 3192;

update public.questions set prompt =
  'Which Japanese anime follows Ash Ketchum and Pikachu?'
 where id = 3196;

update public.questions set prompt =
  'Which musical is set in a Parisian cabaret with a red windmill on its roof?'
 where id = 3233;

update public.questions set prompt =
  'Which rock band recorded Stairway to Heaven on their untitled fourth album?'
 where id = 3234;

update public.questions set prompt =
  'Which Tchaikovsky ballet follows Clara on Christmas Eve into the Land of Sweets?'
 where id = 3288;

update public.questions set prompt =
  'Which Australian cricket ground holds one of the largest crowds in the sport?'
 where id = 3347;

update public.questions set prompt =
  'Which Brazilian martial art blends acrobatic kicks with dance and live music?'
 where id = 3389;

update public.questions set prompt =
  'Which race is held on the Brickyard oval each Memorial Day weekend?'
 where id = 3425;

update public.questions set prompt =
  'Which physicist proposed that black holes slowly radiate and evaporate?'
 where id = 3511;

update public.questions set prompt =
  'Which scale replaced the Richter scale for measuring the size of earthquakes?'
 where id = 3553;

update public.questions set prompt =
  'Which Ilocano folk song is a serenade to a hard-hearted lady?'
 where id = 3630;

update public.questions set prompt =
  'Which GMA news magazine has run on Sunday nights since 2004?'
 where id = 3634;

update public.questions set prompt =
  'Which Mesopotamian epic follows a king of Uruk searching for immortality?'
 where id = 3802;

update public.questions set prompt =
  'Which Norse collection of myths survives in a verse version and one by Snorri Sturluson?'
 where id = 3808;

update public.questions set prompt =
  'Which French epic tells of Charlemagne''s rearguard destroyed at Roncevaux Pass?'
 where id = 3811;

update public.questions set prompt =
  'Which American inventor devised the dot-and-dash telegraph code?'
 where id = 3928;

update public.questions set prompt =
  'Which Taiwanese skyscraper was the world''s tallest from 2004 to 2010?'
 where id = 3941;

update public.questions set prompt =
  'Which Sega game series features a blue mascot who runs faster than sound?'
 where id = 3977;

update public.questions set prompt =
  'Which ancient Ethiopian kingdom raised giant stone obelisks and minted its own coins?'
 where id = 3998;

update public.questions set prompt =
  'What kind of attack destroyed Hiroshima in 1945?'
 where id = 4044;

update public.questions set prompt =
  'Which 1948-49 operation flew food and coal into a blockaded city for eleven months?'
 where id = 4051;

update public.questions set prompt =
  'Which event saw hijacked airliners flown into the World Trade Center and the Pentagon?'
 where id = 4063;

update public.questions set prompt =
  'Which US president warned European powers against further colonisation of the Americas in 1823?'
 where id = 4073;

update public.questions set prompt =
  'Which war between the US and Britain saw the White House burned in 1814?'
 where id = 4123;

update public.questions set prompt =
  'Which language is official in New Zealand alongside English and sign language?'
 where id = 4214;

select count(*) as rewritten
from public.questions
where id in (2489, 2497, 2503, 2614, 2626, 2642, 2856, 2911, 2937, 2973, 3053,
             3169, 3180, 3181, 3188, 3192, 3196, 3233, 3234, 3288, 3347, 3389,
             3425, 3511, 3553, 3630, 3634, 3802, 3808, 3811, 3928, 3941, 3977,
             3998, 4044, 4051, 4063, 4073, 4123, 4214)
  and updated_at > created_at;
