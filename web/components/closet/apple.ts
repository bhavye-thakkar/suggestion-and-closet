/** Safari on an iPhone or iPad, where touching and holding a picture makes iOS itself lift the thing under the finger and
 *  offer "Copy Subject". An iPad calls itself a Mac, but a Mac has no touch screen; the other browsers on iOS carry marks
 *  of their own and have their own menus, and an app's built-in browser doesn't say Safari.
 *  Written from Apple's and the browsers' documented behaviour: there is no iPhone or iPad here to try it on. */
export const appleSafari = ({ userAgent, platform, maxTouchPoints }: Pick<Navigator, "userAgent" | "platform" | "maxTouchPoints">) =>
  (/iP(hone|ad|od)/.test(userAgent) || (platform === "MacIntel" && maxTouchPoints > 1)) &&
  /Safari\//.test(userAgent) &&
  !/(CriOS|FxiOS|EdgiOS|OPiOS|OPT|GSA|DuckDuckGo|YaBrowser|Brave)\b/.test(userAgent);
