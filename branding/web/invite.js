// Invite page: keeps the code for the app and points the Play button at it.
(function () {
    var parts = location.pathname.split('/').filter(Boolean);
    var code = (parts[1] || new URLSearchParams(location.search).get('invite') || '').toUpperCase();
    if (!/^[A-Z0-9]{6}$/.test(code)) code = '';
    if (code) {
      document.getElementById('code').textContent = code;
      try { localStorage.setItem('flutter.pending_invite', JSON.stringify(code)); } catch (e) {}
      var ref = encodeURIComponent('utm_source=invite&utm_medium=friend&utm_campaign=invite&utm_content=' + code);
      document.getElementById('play').href = 'https://play.google.com/store/apps/details?id=com.Qetaatak&referrer=' + ref;
      document.getElementById('web').href = '/?invite=' + code;
    } else {
      document.getElementById('code').style.display = 'none';
    }
  })();
