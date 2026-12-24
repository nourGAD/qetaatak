-- New features in "مزايا قطعتك" + one announcement to everyone. Safe to rerun.
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (30, false, '🏗️', 'أسعار الحديد ومواد البنا', 'Steel and building materials prices',
  'أسعار الحديد (عز، بشاي، المصريين، الجارحي، السويس، المراكبي) والأسمنت والطوب أول بأول، في الأخبار ← «أسعار مواد البنا».',
  'Steel (Ezz, Beshay, Al Masryeen, Al Garhy, Suez, Al Marakby), cement and bricks prices, kept fresh — News → "Building materials".'),
 (31, false, '🧮', 'حاسبة تكلفة البنا', 'Building cost calculator',
  'اكتب مساحة الدور وعدد الأدوار، والحاسبة تقولك محتاج كام طن حديد وأسمنت وكام طوبة وتكلفتهم بأسعار النهارده.',
  'Enter the floor area and number of floors to see how much steel, cement and bricks you need and what they cost at today''s prices.'),
 (32, false, '🏨', 'فنادق ومنتجعات', 'Hotels and resorts',
  'قسم للفنادق وعروضها: الساحل، الغردقة، شرم ودهب، السخنة، القاهرة، الأقصر وأسوان وشاليهات — بأسعار من Booking وAgoda والمسافر، والفنادق تقدر تنزّل عروضها.',
  'A section for hotels and their offers: North Coast, Hurghada, Sharm and Dahab, Sokhna, Cairo, Luxor and Aswan and chalets — with prices from Booking, Agoda and Almosafer, and hotels can post their offers.'),
 (33, false, '🔨', 'بيع بالمزايدة', 'Sell by auction',
  'وانت بتضيف إعلان اختار «بيع بالمزايدة»: حدد سعر البداية والمدة، والناس تزايد، وتوصلك إشعارات بكل مزايدة، والكسبان يتفتحله شات معاك.',
  'When posting an ad choose "Sell by auction": set the starting price and length, people bid, you get a notice for each bid, and the winner gets a chat with you.'),
 (34, false, '🔒', 'خصوصية الشات', 'Private chats',
  'صور وفويسات الشات بقت خاصة: محدش يقدر يفتحها غير اللي في المحادثة.',
  'Chat photos and voice notes are private: only the people in the conversation can open them.'),
 (35, true, '🎉', 'جديد: أسعار البنا والحاسبة والفنادق والمزايدة', 'New: building prices, cost calculator, hotels and auctions',
  'أسعار الحديد والأسمنت والطوب أول بأول، وحاسبة تكلفة البنا، وقسم الفنادق وعروضها، والبيع بالمزايدة 🔨 — وكمان شات أكثر خصوصية. حدّث التطبيق وجرّب!',
  'Steel, cement and bricks prices, a building cost calculator, a hotels section with offers, and selling by auction 🔨 — plus more private chats. Update the app and try them!')
on conflict (title_ar) do nothing;

select json_build_object('features', (select count(*) from public.app_features));
