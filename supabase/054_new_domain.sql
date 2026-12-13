-- 054: switch to qetaatak.com: welcome messages carry invite links on the new address.

create or replace function private.welcome_messages(p_name text, p_code text)
returns text[] language sql immutable as $$
  select array[
    'أهلاً بيك في قطعتك يا ' || coalesce(nullif(split_part(trim(coalesce(p_name, '')), ' ', 1), ''), 'صاحبنا') || ' 👋' || E'\n' ||
    'إحنا فريق قطعتك، ومبسوطين إنك معانا! قطعتك هو المكان اللي تبيع وتشتري وتطلب فيه أي حاجة في مصر، ببلاش.' || E'\n\n' ||
    'أهم الأقسام:' || E'\n' ||
    '🚗 عربيات وقطع غيار' || E'\n' ||
    '📱 موبايلات وإلكترونيات وأجهزة منزلية' || E'\n' ||
    '🏠 عقارات، وأثاث وفرش' || E'\n' ||
    '👗 أزياء وموضة، وعناية وجمال، وأطفال' || E'\n' ||
    '💼 وظائف، وتعليم وكورسات' || E'\n' ||
    '🛠️ خدمات وصنايعية، وساعدني في منطقتي (تصليح، تركيب، جنينة، مشاوير)' || E'\n' ||
    '🚙 مشاوير وتوصيل، وخروجات ورحلات، وسفر وتذاكر' || E'\n' ||
    '🐾 حيوانات أليفة، ورعاية الحيوانات وأنت مسافر' || E'\n' ||
    '🍲 أكل بيتي، وفواكه وخضار، ولحوم وألبان' || E'\n' ||
    '🧱 بناء وتشطيبات، ومعدات، ومكن صناعي' || E'\n' ||
    '🎁 ببلاش، وعروض وخصومات' || E'\n' ||
    'وأقسام تانية كتير تلاقيها في الصفحة الرئيسية.',

    'إزاي تستفيد من قطعتك ✨' || E'\n' ||
    '• نزّل إعلانك ببلاش في دقيقة، سواء بتبيع أو بتطلب حاجة محتاجها' || E'\n' ||
    '• دوّر مرة واحدة يطلعلك إعلانات الناس وأسعار المتاجر الكبيرة، وقارن بينهم' || E'\n' ||
    '• قسم "أقل من 100 / 200 / 500 جنيه" للحاجات الرخيصة' || E'\n' ||
    '• فعّل تنبيه على أي حاجة بتدور عليها، وأول ما تنزل يوصلك إشعار' || E'\n' ||
    '• كلّم البايع شات من غير ما تدي رقمك' || E'\n' ||
    '• أكّد رقمك على واتساب وخد علامة "رقم متأكد" عشان الناس تثق فيك' || E'\n' ||
    '• صفحة سفر تقارن أسعار الطيران والأتوبيسات والقطارات والفنادق',

    'عندنا عرض ليك 🎁' || E'\n' ||
    'اعمل حاجتين بس:' || E'\n' ||
    '1️⃣ ابعت لينك الدعوة بتاعك لـ 3 من أصحابك، ولما يسجّلوا منه الدعوة بتتحسب لوحدها:' || E'\n' ||
    'https://qetaatak.com/i/' || coalesce(p_code, '') || E'\n' ||
    '   (أو يكتبوا كودك ' || coalesce(p_code, '') || ' من "حسابي ← عندك كود دعوة؟")' || E'\n' ||
    '2️⃣ انزل أول بوست في أي قسم، بيع أو طلب' || E'\n\n' ||
    'وساعتها نفعّلك متجر موثّق مجاناً وتبقى "شريك قطعتك" دايماً، وده بيظهر جنب اسمك في كل إعلاناتك 🤝' || E'\n' ||
    'لما تخلّص المهمة ادخل "حسابي ← نقاطي ورتبتي" واضغط "اطلب المكافأة".',

    'نقاطك ورتبتك 🏆' || E'\n' ||
    'كل حاجة بتعملها في قطعتك بتجمّعلك نقط:' || E'\n' ||
    '• كل إعلان تنزّله: 10 نقط' || E'\n' ||
    '• كل صاحب يسجّل بكودك: 50 نقطة' || E'\n' ||
    '• تأكيد رقمك: 20 نقطة' || E'\n' ||
    '• كل تقييم ياخده حسابك: 5 نقط' || E'\n\n' ||
    'والرتب والمكافآت:' || E'\n' ||
    '🥉 برونزي (100 نقطة): إعلان مميز مجاني 3 أيام' || E'\n' ||
    '🥈 فضي (300 نقطة): متجر شهر مجاناً' || E'\n' ||
    '🥇 ذهبي (700 نقطة): متجر 3 شهور مجاناً' || E'\n' ||
    '💎 شريك قطعتك (1500 نقطة): متجر دايم مجاناً وأولوية في الظهور' || E'\n\n' ||
    'تابع نقطك من "حسابي ← نقاطي ورتبتي". ولو عندك أي سؤال، ابعتلنا هنا في أي وقت 💬'
  ];
$$;

create or replace function private.welcome_messages_en(p_name text, p_code text)
returns text[] language sql immutable as $$
  select array[
    'Welcome to Qetaatak, ' || coalesce(nullif(split_part(trim(coalesce(p_name, '')), ' ', 1), ''), 'friend') || ' 👋' || E'\n' ||
    'We are the Qetaatak team and we are happy to have you! Qetaatak is where you buy, sell and ask for anything, free.' || E'\n\n' ||
    'Main sections:' || E'\n' ||
    '🚗 Vehicles & parts' || E'\n' ||
    '📱 Phones, electronics & home appliances' || E'\n' ||
    '🏠 Real estate, furniture & home' || E'\n' ||
    '👗 Fashion, beauty & kids' || E'\n' ||
    '💼 Jobs, education & courses' || E'\n' ||
    '🛠️ Services, and Help nearby (repairs, installs, garden, errands)' || E'\n' ||
    '🚙 Rides, trips & outings, travel & tickets' || E'\n' ||
    '🎟️ Tickets & coupons' || E'\n' ||
    '🐾 Pets, and pet care while you travel' || E'\n' ||
    '🍲 Home food, fruit & vegetables, meat & dairy' || E'\n' ||
    '🎁 Free stuff, offers & deals' || E'\n' ||
    'And many more on the home page.',

    'How to get the most out of Qetaatak ✨' || E'\n' ||
    '• Post an ad for free in a minute, selling or asking for something' || E'\n' ||
    '• Search once and see people''s ads and big-store prices side by side' || E'\n' ||
    '• "Under 100 / 200 / 500" for cheap finds' || E'\n' ||
    '• Set an alert on anything you are looking for and get notified when it is posted' || E'\n' ||
    '• Chat with sellers without sharing your number' || E'\n' ||
    '• Verify your number on WhatsApp for the "verified" badge' || E'\n' ||
    '• A travel page that compares flights, buses, trains and hotels',

    'We have an offer for you 🎁' || E'\n' ||
    'Just two things:' || E'\n' ||
    '1️⃣ Send your invite link to 3 friends; when they sign up from it, it counts automatically:' || E'\n' ||
    'https://qetaatak.com/i/' || coalesce(p_code, '') || E'\n' ||
    '   (or they enter your code ' || coalesce(p_code, '') || ' in "Account → Have an invite code?")' || E'\n' ||
    '2️⃣ Post your first ad in any section, selling or asking' || E'\n\n' ||
    'Then we open a free verified store for you and you become a "Qetaatak Partner" for good 🤝' || E'\n' ||
    'When you are done, open "Account → My points & rank" and tap "Claim".',

    'Your points & rank 🏆' || E'\n' ||
    'Everything you do earns points:' || E'\n' ||
    '• Each ad you post: 10 points' || E'\n' ||
    '• Each friend who joins with your code: 50 points' || E'\n' ||
    '• Verifying your number: 20 points' || E'\n' ||
    '• Each review you receive: 5 points' || E'\n\n' ||
    'Ranks & rewards:' || E'\n' ||
    '🥉 Bronze (100): a free featured ad for 3 days' || E'\n' ||
    '🥈 Silver (300): a free store for 1 month' || E'\n' ||
    '🥇 Gold (700): a free store for 3 months' || E'\n' ||
    '💎 Qetaatak Partner (1500): a permanent free store and priority placement' || E'\n\n' ||
    'Follow your points in "Account → My points & rank". Any question? Write to us here any time 💬'
  ];
$$;
