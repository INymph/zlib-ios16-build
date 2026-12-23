// Values injected by the iOS host at document start. They are absent in a
// regular browser, where the setup token is entered manually instead.
interface Window {
  __ZLIB_IOS__?: boolean;
  __ZLIB_SETUP_TOKEN__?: string;
}
