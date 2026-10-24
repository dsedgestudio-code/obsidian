// Removes the HTML splash once Flutter has drawn. A file rather than an inline
// script so the Content-Security-Policy can refuse every inline script.
window.addEventListener('flutter-first-frame', function () {
  var s = document.getElementById('splash');
  s.classList.add('gone');
  setTimeout(function () { s.remove(); }, 400);
});
