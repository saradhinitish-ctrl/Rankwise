// Rankwise site: OS order on /download, download start, rolling counters, carousel, reveal. No tracking.
(function () {
  var d = document, reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  var ua = navigator.userAgent, android = /Android/i.test(ua);

  var order = d.querySelector('[data-os-order]');
  if (order && android) order.insertBefore(order.querySelector('[data-os="android"]'), order.firstChild);

  var start = d.querySelector('[data-start]');
  if (start) setTimeout(function () { location.href = start.getAttribute('data-start'); }, 700);

  var io = 'IntersectionObserver' in window ? new IntersectionObserver(function (es) {
    es.forEach(function (e) {
      if (!e.isIntersecting) return;
      io.unobserve(e.target);
      if (e.target.roll) e.target.roll(); else e.target.classList.add('in');
    });
  }, { rootMargin: '0px 0px -12% 0px' }) : null;

  d.querySelectorAll('.reveal').forEach(function (el) { io ? io.observe(el) : el.classList.add('in'); });

  if (!reduce && io) d.querySelectorAll('[data-count]').forEach(function (el) {
    var text = el.textContent, cols = [], sr = d.createElement('span');
    el.textContent = '';
    sr.className = 'sr'; sr.textContent = text; el.appendChild(sr);
    for (var i = 0; i < text.length; i++) {
      var ch = text[i];
      if (ch < '0' || ch > '9') { el.appendChild(d.createTextNode(ch)); continue; }
      var w = d.createElement('span'), s = d.createElement('span');
      w.className = 'd'; w.setAttribute('aria-hidden', 'true');
      s.textContent = '0123456789'.split('').join('\n');
      s.style.whiteSpace = 'pre'; s.style.lineHeight = '1em';
      s.style.transitionDelay = (cols.length * 70) + 'ms';
      w.appendChild(s); el.appendChild(w); cols.push([s, +ch]);
    }
    el.roll = function () { cols.forEach(function (c) { c[0].style.transform = 'translateY(' + (-c[1]) + 'em)'; }); };
    io.observe(el);
  });

  d.querySelectorAll('[data-car]').forEach(function (car) {
    var t = car.querySelector('.car-track');
    car.querySelectorAll('[data-dir]').forEach(function (b) {
      b.addEventListener('click', function () {
        var step = t.firstElementChild.getBoundingClientRect().width + 32;
        t.scrollBy({ left: step * +b.getAttribute('data-dir'), behavior: reduce ? 'auto' : 'smooth' });
      });
    });
    var down = false, x0 = 0, s0 = 0;
    t.addEventListener('pointerdown', function (e) { if (e.pointerType !== 'mouse') return; down = true; x0 = e.clientX; s0 = t.scrollLeft; t.style.scrollSnapType = 'none'; });
    addEventListener('pointermove', function (e) { if (down) t.scrollLeft = s0 - (e.clientX - x0); });
    addEventListener('pointerup', function () { if (!down) return; down = false; t.style.scrollSnapType = ''; });
    t.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') { e.preventDefault(); car.querySelector('[data-dir="' + (e.key === 'ArrowRight' ? 1 : -1) + '"]').click(); }
    });
  });
})();
