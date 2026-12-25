// Vendor and Balsm marks for the backup screens, drawn in their own colours
// (`base.jsx` BRAND_ICONS `brand-gdrive`; `assets/icon.svg`, the Balsm mark).
// The app draws the same marks in `widgets/badges.dart`; this module cannot
// import the app, so it keeps its own copies.

/// iCloud's blue cloud (`brand-icloud`).
const kBackupICloudSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 42"><path d="M17 42C7.6 42 0 35.3 0 27c0-7 5.4-12.9 12.7-14.6C15.4 5.1 22.6 0 31 0c9.2 0 17 6.1 19 14.4C58 15 64 21 64 28.5 64 36 57.8 42 50 42H17z" fill="#2B8CF7"/></svg>';

/// Google Drive's multicolour triangle (`brand-gdrive`).
const kBackupDriveSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 87.3 78"><path d="m6.6 66.85 3.85 6.65c.8 1.4 1.95 2.5 3.3 3.3l13.75-23.8h-27.5c0 1.55.4 3.1 1.2 4.5z" fill="#0066da"/><path d="m43.65 25-13.75-23.8c-1.35.8-2.5 1.9-3.3 3.3l-25.4 44a9.06 9.06 0 0 0 -1.2 4.5h27.5z" fill="#00ac47"/><path d="m73.55 76.8c1.35-.8 2.5-1.9 3.3-3.3l1.6-2.75 7.65-13.25c.8-1.4 1.2-2.95 1.2-4.5h-27.502l5.852 11.5z" fill="#ea4335"/><path d="m43.65 25 13.75-23.8c-1.35-.8-2.9-1.2-4.5-1.2h-18.5c-1.6 0-3.15.45-4.5 1.2z" fill="#00832d"/><path d="m59.8 53h-32.3l-13.75 23.8c1.35.8 2.9 1.2 4.5 1.2h50.8c1.6 0 3.15-.45 4.5-1.2z" fill="#2684fc"/><path d="m73.4 26.5-12.7-22c-.8-1.4-1.95-2.5-3.3-3.3l-13.75 23.8 16.15 28h27.45c0-1.55-.4-3.1-1.2-4.5z" fill="#ffba00"/></svg>';

/// The Balsm mark (`app/assets/brand/icon.svg`, comments and titles removed:
/// the tiles that show it exclude it from semantics and name the cloud in text).
const kBackupBalsmMarkSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="18.24 11.42 712.52 683.39" width="712.52" height="683.39">
<defs>
<path id="ribbon" d="M251.822 129.569C225.217 146.988 232.086 191.44 240.141 220.338C252.798 209.967 271.894 209.174 287.05 213.373C300.471 217.091 312.46 224.481 324.756 230.808C337.68 237.458 351.179 243.121 365.484 246.059C394.382 251.995 424.073 245.073 449.488 230.795C463.111 223.142 474.771541 213.521675 487.681541 204.951675C512.67604 188.360942 552.829767 168.091711 577.617617 188.011803C557.996617 158.992803 527.883 136.68 493.532 128.783C479.521 125.562 464.884 124.891 450.776 127.98C434.357 131.575 421.266 140.456 406.004 146.658C395.45 150.947 384.177 153.332 372.75 152.747C359.914 152.09 347.874 147.808 336.387 142.279C327.657 138.077 319.135 133.397 309.972 130.166C291.124 123.52 270.874 124.083 251.822 129.569Z"/>
<circle id="head" cx="374.5" cy="70.08" r="58.65"/>
<linearGradient id="ribbon-axis" gradientUnits="userSpaceOnUse" x1="236.232" y1="170.556" x2="557.445" y2="187.401"/>
<linearGradient id="gradient-aqua" gradientUnits="userSpaceOnUse" x1="236.232" y1="170.556" x2="557.445" y2="187.401"><stop offset="0" stop-color="#018985"/><stop offset="0.062" stop-color="#03938F"/><stop offset="0.125" stop-color="#049E99"/><stop offset="0.188" stop-color="#04A7A2"/><stop offset="0.25" stop-color="#04ADA8"/><stop offset="0.312" stop-color="#05B2AD"/><stop offset="0.375" stop-color="#03B7B1"/><stop offset="0.435" stop-color="#02BBB5"/><stop offset="0.5" stop-color="#02C0B9"/><stop offset="0.562" stop-color="#04C4BE"/><stop offset="0.625" stop-color="#04C8C1"/><stop offset="0.688" stop-color="#02CCC5"/><stop offset="0.75" stop-color="#01CFC8"/><stop offset="0.812" stop-color="#03D3CC"/><stop offset="0.875" stop-color="#03D5CE"/><stop offset="0.938" stop-color="#06D6CF"/><stop offset="1" stop-color="#02D4CD"/></linearGradient>
<linearGradient id="gradient-blue" gradientUnits="userSpaceOnUse" x1="236.232" y1="170.556" x2="557.445" y2="187.401"><stop offset="0" stop-color="#005AB3"/><stop offset="0.062" stop-color="#0563C1"/><stop offset="0.125" stop-color="#0B6CD0"/><stop offset="0.188" stop-color="#1073DD"/><stop offset="0.25" stop-color="#1278E8"/><stop offset="0.312" stop-color="#127CF0"/><stop offset="0.375" stop-color="#1280F8"/><stop offset="0.435" stop-color="#1283FF"/><stop offset="0.5" stop-color="#1F88FF"/><stop offset="0.562" stop-color="#298DFF"/><stop offset="0.625" stop-color="#3191FF"/><stop offset="0.688" stop-color="#3996FF"/><stop offset="0.75" stop-color="#3F9AFF"/><stop offset="0.812" stop-color="#459DFF"/><stop offset="0.875" stop-color="#4AA0FF"/><stop offset="0.938" stop-color="#4AA0FF"/><stop offset="1" stop-color="#479EFF"/></linearGradient>
<linearGradient id="gradient-emerald" gradientUnits="userSpaceOnUse" x1="236.232" y1="170.556" x2="557.445" y2="187.401"><stop offset="0" stop-color="#009178"/><stop offset="0.062" stop-color="#029B80"/><stop offset="0.125" stop-color="#01A689"/><stop offset="0.188" stop-color="#01AF91"/><stop offset="0.25" stop-color="#02B696"/><stop offset="0.312" stop-color="#03BB9B"/><stop offset="0.375" stop-color="#01C09F"/><stop offset="0.435" stop-color="#01C4A2"/><stop offset="0.5" stop-color="#01C9A6"/><stop offset="0.562" stop-color="#03CDAA"/><stop offset="0.625" stop-color="#04D1AD"/><stop offset="0.688" stop-color="#02D5B0"/><stop offset="0.75" stop-color="#02D9B3"/><stop offset="0.812" stop-color="#04DCB6"/><stop offset="0.875" stop-color="#05DFB9"/><stop offset="0.938" stop-color="#07DFB9"/><stop offset="1" stop-color="#03DDB7"/></linearGradient>
<linearGradient id="gradient-violet" gradientUnits="userSpaceOnUse" x1="236.232" y1="170.556" x2="557.445" y2="187.401"><stop offset="0" stop-color="#4A2299"/><stop offset="0.062" stop-color="#512CA2"/><stop offset="0.125" stop-color="#5A37AD"/><stop offset="0.188" stop-color="#613EB7"/><stop offset="0.25" stop-color="#6643BF"/><stop offset="0.312" stop-color="#6B47C5"/><stop offset="0.375" stop-color="#6E4ACB"/><stop offset="0.435" stop-color="#724DD0"/><stop offset="0.5" stop-color="#7652D2"/><stop offset="0.562" stop-color="#7957D3"/><stop offset="0.625" stop-color="#7C5CD5"/><stop offset="0.688" stop-color="#8060D5"/><stop offset="0.75" stop-color="#8464D6"/><stop offset="0.812" stop-color="#8668D8"/><stop offset="0.875" stop-color="#886AD8"/><stop offset="0.938" stop-color="#896BD9"/><stop offset="1" stop-color="#8769D8"/></linearGradient>
<linearGradient id="gradient-mint" gradientUnits="userSpaceOnUse" x1="236.232" y1="170.556" x2="557.445" y2="187.401"><stop offset="0" stop-color="#12A84C"/><stop offset="0.062" stop-color="#26B155"/><stop offset="0.125" stop-color="#35BB5F"/><stop offset="0.188" stop-color="#40C468"/><stop offset="0.25" stop-color="#47CA6F"/><stop offset="0.312" stop-color="#4CCF75"/><stop offset="0.375" stop-color="#51D37B"/><stop offset="0.435" stop-color="#55D77F"/><stop offset="0.5" stop-color="#62DA88"/><stop offset="0.562" stop-color="#6CDC90"/><stop offset="0.625" stop-color="#74DF97"/><stop offset="0.688" stop-color="#7AE29B"/><stop offset="0.75" stop-color="#7EE6A0"/><stop offset="0.812" stop-color="#81E9A2"/><stop offset="0.875" stop-color="#83EBA4"/><stop offset="0.938" stop-color="#84ECA5"/><stop offset="1" stop-color="#82EAA3"/></linearGradient>
<linearGradient id="head-axis" gradientUnits="userSpaceOnUse" x1="351.036" y1="11.420" x2="397.964" y2="128.740"/>
<linearGradient id="head-aqua" gradientUnits="userSpaceOnUse" x1="351.036" y1="11.420" x2="397.964" y2="128.740"><stop offset="0" stop-color="#00CFC9"/><stop offset="1" stop-color="#19B0AB"/></linearGradient>
<linearGradient id="head-blue" gradientUnits="userSpaceOnUse" x1="351.036" y1="11.420" x2="397.964" y2="128.740"><stop offset="0" stop-color="#3D98FF"/><stop offset="1" stop-color="#0076F6"/></linearGradient>
<linearGradient id="head-emerald" gradientUnits="userSpaceOnUse" x1="351.036" y1="11.420" x2="397.964" y2="128.740"><stop offset="0" stop-color="#00D9B3"/><stop offset="1" stop-color="#19B899"/></linearGradient>
<linearGradient id="head-violet" gradientUnits="userSpaceOnUse" x1="351.036" y1="11.420" x2="397.964" y2="128.740"><stop offset="0" stop-color="#8463D6"/><stop offset="1" stop-color="#673FCC"/></linearGradient>
<linearGradient id="head-mint" gradientUnits="userSpaceOnUse" x1="351.036" y1="11.420" x2="397.964" y2="128.740"><stop offset="0" stop-color="#75E598"/><stop offset="1" stop-color="#3CCC6C"/></linearGradient>
</defs>
<g id="ring">
<use href="#ribbon" fill="url(#gradient-aqua)"/>
<use href="#ribbon" transform="rotate(72 374.5 383)" fill="url(#gradient-blue)"/>
<use href="#ribbon" transform="rotate(144 374.5 383)" fill="url(#gradient-emerald)"/>
<use href="#ribbon" transform="rotate(216 374.5 383)" fill="url(#gradient-violet)"/>
<use href="#ribbon" transform="rotate(288 374.5 383)" fill="url(#gradient-mint)"/>
</g>
<g id="heads">
<use href="#head" fill="url(#head-aqua)"/>
<use href="#head" transform="rotate(72 374.5 383)" fill="url(#head-blue)"/>
<use href="#head" transform="rotate(144 374.5 383)" fill="url(#head-emerald)"/>
<use href="#head" transform="rotate(216 374.5 383)" fill="url(#head-violet)"/>
<use href="#head" transform="rotate(288 374.5 383)" fill="url(#head-mint)"/>
</g>
</svg>
''';
