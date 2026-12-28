// One link for every phone: qetaatak.com/get (and /cv, /sahtein, /pdf, /rate…).
// iPhone → App Store, Android → Google Play, computer → a page with both buttons.
(function () {
  var APPS = {
    get: {
      name: 'قطعتك Qetaatak', title: 'نزّل قطعتك 📲',
      desc: 'اشتري وبيع وقارن أسعار، وظايف وخدمات وعروض… في تطبيق واحد ببلاش.',
      ios: 'https://apps.apple.com/app/id6852179241',
      android: 'https://play.google.com/store/apps/details?id=com.Qetaatak',
      web: '/', icon: '/icons/Icon-192.png'
    },
    cv: {
      name: 'CV Match', title: 'اعمل CV احترافي في دقيقة 📄',
      desc: 'CV Match: سيرة ذاتية بشكل احترافي، فحص ATS، ونسبة توافقك مع الوظيفة، ورسالة تقديم جاهزة.',
      ios: 'https://apps.apple.com/app/id6852426111',
      android: 'https://play.google.com/store/apps/details?id=app.cvmatch.resume'
    },
    sahtein: {
      name: 'صحتين Sahtein', title: 'صحتين: السعرات والجيم 💪',
      desc: 'احسب سعراتك، سجّل أكلك بالصورة، وتمارين للجيم والبيت بالعربي.',
      ios: 'https://apps.apple.com/app/id6852425774',
      android: 'https://play.google.com/store/apps/details?id=com.nourgad.sahtein'
    },
    pdf: {
      name: 'PDF Toolkit', title: 'كل أدوات الـ PDF في جيبك 📑',
      desc: 'سكان، دمج، تقسيم، ضغط وتعديل ملفات PDF من الموبايل، ومن غير نت.',
      ios: 'https://apps.apple.com/app/id6852426206',
      android: 'https://play.google.com/store/apps/details?id=pdf.toolkit'
    }
  };
  var aliases = { download: 'get', app: 'get', apps: 'get', rate: 'get', review: 'get', 'cv-match': 'cv', diet: 'sahtein', gym: 'sahtein', 'pdf-toolkit': 'pdf' };
  var parts = location.pathname.split('/').filter(Boolean);
  var key = (parts[0] || 'get').toLowerCase();
  var rate = key === 'rate' || key === 'review' || new URLSearchParams(location.search).has('rate');
  key = aliases[key] || key;
  var a = APPS[key] || APPS.get;

  var ua = navigator.userAgent || '';
  var isIos = /iPhone|iPad|iPod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  var isAndroid = /Android/i.test(ua);
  var ios = a.ios + (rate ? '?action=write-review' : '');
  var android = a.android + (rate ? '&showAllReviews=true' : '');

  document.title = a.name + ' | تحميل';
  document.getElementById('title').textContent = rate ? 'قيّم ' + a.name + ' ⭐' : a.title;
  document.getElementById('desc').textContent = a.desc;
  if (a.icon) document.getElementById('icon').src = a.icon; else document.getElementById('icon').style.display = 'none';
  document.getElementById('ios').href = ios;
  document.getElementById('android').href = android;
  if (!a.web) document.getElementById('web').style.display = 'none';

  // Our other apps, under the buttons.
  var more = document.getElementById('more');
  Object.keys(APPS).forEach(function (k) {
    if (k === key) return;
    var o = APPS[k];
    var el = document.createElement('a');
    el.href = '/' + k;
    el.innerHTML = '<span>' + o.title + '<small>' + o.name + '</small></span>';
    more.appendChild(el);
  });

  // Straight to the right store on phones.
  var target = isIos ? ios : isAndroid ? android : null;
  if (target) {
    document.getElementById('hint').textContent = 'بنفتحلك المتجر…';
    setTimeout(function () { location.replace(target); }, 350);
  }
})();
