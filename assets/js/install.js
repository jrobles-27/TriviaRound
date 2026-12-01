/* install.html: the add-to-home-screen guide.

   Shows the steps for the visitor's own phone first, offers Chrome's install
   dialog as a button where the browser allows it, and says so plainly when
   the page is already open as the home-screen app. */

import { paintAccount, $ } from './ui.js';
import { isStandalone, isIOS, isAndroid, canPromptInstall, promptInstall } from './push.js';

paintAccount();

$('site-host').textContent = location.host || 'jrobles-27.github.io';

if (isStandalone()) $('already').hidden = false;

// Put the visitor's own platform first; desktop keeps both in the usual order.
const os = isIOS() ? 'ios' : isAndroid() ? 'android' : null;
if (os) {
  const mine = document.querySelector(`.mockmenu[data-os="${os}"]`);
  mine?.parentElement.prepend(mine);
  mine?.classList.add('mockmenu--mine');
}

const btn = $('install-now');
const showButton = () => { btn.hidden = isStandalone() || !canPromptInstall(); };
showButton();
document.addEventListener('tr:installable', showButton);
document.addEventListener('tr:installed', () => { btn.hidden = true; });

btn.addEventListener('click', async () => {
  // The event can only be used once; Chrome fires a fresh one if declined.
  btn.hidden = true;
  await promptInstall();
});
