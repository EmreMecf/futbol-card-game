/// The 20 approved bundled profile portraits. Slugs are stable server IDs.
const avatarSlugs = <String>[
  'avatar_01',
  'avatar_02',
  'avatar_03',
  'avatar_04',
  'avatar_05',
  'avatar_06',
  'avatar_07',
  'avatar_08',
  'avatar_09',
  'avatar_10',
  'avatar_11',
  'avatar_12',
  'avatar_13',
  'avatar_14',
  'avatar_15',
  'avatar_16',
  'avatar_17',
  'avatar_18',
  'avatar_19',
  'avatar_20',
];

String? avatarAsset(String? slug) => avatarSlugs.contains(slug) ? 'assets/v21/avatars/$slug.webp' : null;
