-- Trivia Round — starter data. Run after schema.sql.
-- Safe to re-run: every insert is idempotent on its natural key.

insert into public.categories (slug, name, sort_order) values
  ('history',      'History',        10),
  ('science',      'Science',        20),
  ('mathematics',  'Mathematics',    30),
  ('geography',    'Geography',      40),
  ('technology',   'Technology',     50),
  ('literature',   'Literature',     60),
  ('film-tv',      'Film & TV',      70),
  ('music',        'Music',          80),
  ('sport',        'Sport',          90),
  ('health-body',  'Health & Body', 100),
  ('food',         'Food',          110),
  ('art-design',   'Art & Design',  120),
  ('language',     'Language',      130),
  ('business',     'Business',      140),
  ('politics',     'Politics',      150)
on conflict (slug) do update set name = excluded.name, sort_order = excluded.sort_order;

-- Tags cut across categories, so a question can be History AND Philippines.
insert into public.tags (slug, name) values
  ('philippines',  'Philippines'),
  ('southeast-asia', 'Southeast Asia'),
  ('world',        'World'),
  ('modern',       'Modern'),
  ('classic',      'Classic')
on conflict (slug) do update set name = excluded.name;

-- ------------------------------------------------------------- questions

with c as (select slug, id from public.categories)
insert into public.questions (category_id, difficulty, prompt, options, correct_index, explanation, status)
select c.id, v.difficulty, v.prompt, v.options, v.correct_index, v.explanation, 'live'
from (values
  ('history', 'easy',
   'Which Philippine city is known as the Summer Capital of the country?',
   array['Tagaytay', 'Baguio', 'Sagada', 'Banaue'], 1,
   'Baguio sits about 1,500 m up in the Cordilleras, which keeps it far cooler than the lowlands.'),

  ('history', 'medium',
   'In which year was the Philippine Declaration of Independence from Spain proclaimed?',
   array['1872', '1896', '1898', '1946'], 2,
   'Emilio Aguinaldo proclaimed independence at Kawit, Cavite on 12 June 1898.'),

  ('history', 'medium',
   'Which wall separated East and West Berlin until 1989?',
   array['The Maginot Line', 'The Berlin Wall', 'Hadrian''s Wall', 'The Iron Curtain'], 1,
   'The Berlin Wall stood from 1961 until it was opened in November 1989.'),

  ('history', 'hard',
   'Who was the first woman to serve as President of the Philippines?',
   array['Gloria Macapagal Arroyo', 'Corazon Aquino', 'Imelda Marcos', 'Leni Robredo'], 1,
   'Corazon Aquino took office in 1986 after the People Power Revolution.'),

  ('science', 'easy',
   'What is the chemical symbol for potassium?',
   array['P', 'Pt', 'K', 'Po'], 2,
   'K comes from kalium, the Latin name for potash.'),

  ('science', 'easy',
   'How many bones are there in an adult human body?',
   array['186', '206', '226', '246'], 1,
   'Babies are born with about 270; many fuse during growth, leaving 206.'),

  ('science', 'medium',
   'Which planet has the shortest day in the Solar System?',
   array['Mercury', 'Jupiter', 'Mars', 'Venus'], 1,
   'Jupiter turns once in just under 10 hours despite being the largest planet.'),

  ('science', 'medium',
   'What gas do plants absorb from the atmosphere during photosynthesis?',
   array['Oxygen', 'Nitrogen', 'Carbon dioxide', 'Hydrogen'], 2,
   'Carbon dioxide is combined with water and light energy to make sugars.'),

  ('mathematics', 'easy',
   'How many sides does a dodecagon have?',
   array['10', '12', '14', '20'], 1,
   'Dodeca- is twelve.'),

  ('mathematics', 'medium',
   'What is the value of 15% of 240?',
   array['24', '30', '36', '42'], 2,
   '10% is 24 and 5% is 12, so 15% is 36.'),

  ('mathematics', 'hard',
   'Which of these numbers is prime?',
   array['91', '87', '97', '93'], 2,
   '97 has no divisors other than 1 and itself. 91 is 7 x 13, 87 is 3 x 29, 93 is 3 x 31.'),

  ('geography', 'easy',
   'How many islands make up the Philippine archipelago, as officially counted?',
   array['About 1,700', 'About 7,600', 'About 12,000', 'About 17,500'], 1,
   'The official count rose to 7,641 after a 2016 mapping survey.'),

  ('geography', 'medium',
   'Which is the longest river in Asia?',
   array['Mekong', 'Ganges', 'Yangtze', 'Yellow River'], 2,
   'The Yangtze runs about 6,300 km across China.'),

  ('geography', 'medium',
   'Mount Apo, the highest peak in the Philippines, is on which island?',
   array['Luzon', 'Negros', 'Mindanao', 'Palawan'], 2,
   'Mount Apo rises to 2,954 m on Mindanao, near Davao City.'),

  ('technology', 'easy',
   'What does the "HTTP" in a web address stand for?',
   array['Hyper Transfer Text Protocol', 'Hypertext Transfer Protocol', 'High Transfer Text Process', 'Hosted Text Transfer Protocol'], 1,
   'Hypertext Transfer Protocol, the rules browsers and servers use to talk.'),

  ('technology', 'medium',
   'Which company developed the Python programming language''s original implementation?',
   array['It was created by Guido van Rossum, not a company', 'Microsoft', 'Sun Microsystems', 'IBM'], 0,
   'Guido van Rossum began Python at CWI in the Netherlands in 1989.'),

  ('literature', 'medium',
   'Who wrote the novel "Noli Me Tangere"?',
   array['Andres Bonifacio', 'Jose Rizal', 'Apolinario Mabini', 'Francisco Balagtas'], 1,
   'Rizal published it in Berlin in 1887.'),

  ('literature', 'easy',
   'In which city is Shakespeare''s "Romeo and Juliet" set?',
   array['Venice', 'Verona', 'Florence', 'Milan'], 1,
   'The play opens "In fair Verona, where we lay our scene".'),

  ('film-tv', 'medium',
   'Which film won the Academy Award for Best Picture in 2020?',
   array['1917', 'Joker', 'Parasite', 'Once Upon a Time in Hollywood'], 2,
   'Parasite was the first non-English-language film to win Best Picture.'),

  ('music', 'easy',
   'How many strings does a standard ukulele have?',
   array['Three', 'Four', 'Five', 'Six'], 1,
   'A standard ukulele has four, usually tuned G-C-E-A.'),

  ('sport', 'medium',
   'Which sport is Manny Pacquiao famous for?',
   array['Basketball', 'Boxing', 'Billiards', 'Athletics'], 1,
   'Pacquiao is the only boxer to have held world titles in eight divisions.'),

  ('health-body', 'easy',
   'Which organ produces insulin?',
   array['Liver', 'Pancreas', 'Kidney', 'Spleen'], 1,
   'Beta cells in the pancreas release insulin to regulate blood sugar.'),

  ('food', 'easy',
   'Adobo, a Filipino staple, is defined mainly by cooking meat in what?',
   array['Coconut milk and chilli', 'Vinegar and soy sauce', 'Tomato and onion', 'Tamarind broth'], 1,
   'The vinegar both flavours and preserves, which is the point of the method.'),

  ('language', 'medium',
   'How many letters are in the modern Filipino alphabet?',
   array['20', '26', '28', '31'], 2,
   'The 1987 Filipino alphabet has 28 letters, adding C, F, J, N with tilde, Q, V, X and Z to the older Abakada.'),

  ('business', 'medium',
   'What does "IPO" stand for in finance?',
   array['Internal Profit Operation', 'Initial Public Offering', 'Investment Portfolio Order', 'Indexed Payout Option'], 1,
   'An Initial Public Offering is the first sale of a company''s shares to the public.')
) as v(cat_slug, difficulty, prompt, options, correct_index, explanation)
join c on c.slug = v.cat_slug
on conflict do nothing;

-- Tag the Philippine questions so they can be served as a cross-category set.
insert into public.question_tags (question_id, tag_id)
select q.id, t.id
from public.questions q, public.tags t
where t.slug = 'philippines'
  and q.prompt in (
    'Which Philippine city is known as the Summer Capital of the country?',
    'In which year was the Philippine Declaration of Independence from Spain proclaimed?',
    'Who was the first woman to serve as President of the Philippines?',
    'How many islands make up the Philippine archipelago, as officially counted?',
    'Mount Apo, the highest peak in the Philippines, is on which island?',
    'Who wrote the novel "Noli Me Tangere"?',
    'Which sport is Manny Pacquiao famous for?',
    'Adobo, a Filipino staple, is defined mainly by cooking meat in what?',
    'How many letters are in the modern Filipino alphabet?'
  )
on conflict do nothing;

-- Build today's round so the site has something to serve immediately.
select public.build_daily_set();
