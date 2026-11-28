// AppLibrary — Bibliothèque d'apps façon iPadOS pour SpringBoard (iOS 8 → 10)
// Aucune API postérieure à iOS 8 (pas de UIStackView, pas de NSLayoutAnchor).

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#define AL_BTN_TAG    0x414C4942
#define AL_COUNTS_KEY @"AppLibraryLaunchCounts"

// ---------------------------------------------------------------- API privées
@interface SBApplication : NSObject
- (id)path;
- (id)displayName;
@end
@interface SBIcon : NSObject
- (id)applicationBundleID;
- (id)application;
- (id)displayName;
- (id)generateIconImage:(int)format;
@end
@interface SBIconModel : NSObject
- (NSSet *)leafIcons;
- (BOOL)isIconVisible:(id)icon;
@end
@interface SBIconController : NSObject
+ (id)sharedInstance;
- (id)model;
@end
@interface UIApplication (ALPrivate)
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
@end
@interface SBDockView : UIView
@end

@interface SBUIController : NSObject
@end

static void ALShow(void);
static void ALHide(void);
static BOOL gGlyphReal = NO;          // le bouton du Dock affiche de vraies icônes
static __weak UIView *gDock = nil;    // le Dock de SpringBoard

// ---------------------------------------------------------------- Catégories
static NSString *const kSuggest   = @"Suggestions";
static NSString *const kRecent    = @"Ajouts récents";
static NSString *const kSocial    = @"Réseaux sociaux";
static NSString *const kEntertain = @"Divertissement";
static NSString *const kProd      = @"Productivité et finance";
static NSString *const kCreative  = @"Créativité";
static NSString *const kInfo      = @"Informations et lecture";
static NSString *const kTravel    = @"Voyages";
static NSString *const kUtil      = @"Utilitaires";
static NSString *const kGames     = @"Jeux";
static NSString *const kShop      = @"Shopping et nourriture";
static NSString *const kOther     = @"Autres";

static NSArray *ALCategoryOrder(void) {
    return @[kSocial, kEntertain, kProd, kCreative, kInfo, kTravel, kUtil, kGames, kShop, kOther];
}

static NSDictionary *ALSystemMap(void) {
    return @{
        @"com.apple.MobileSMS": kSocial,   @"com.apple.mobilephone": kSocial,
        @"com.apple.facetime": kSocial,
        @"com.apple.mobilemail": kProd,    @"com.apple.mobilecal": kProd,
        @"com.apple.mobilenotes": kProd,   @"com.apple.reminders": kProd,
        @"com.apple.Passbook": kProd,
        @"com.apple.mobileslideshow": kCreative, @"com.apple.camera": kCreative,
        @"com.apple.Photo-Booth": kCreative,
        @"com.apple.Music": kEntertain,    @"com.apple.mobileipod": kEntertain,
        @"com.apple.videos": kEntertain,   @"com.apple.podcasts": kEntertain,
        @"com.apple.gamecenter": kGames,
        @"com.apple.iBooks": kInfo,        @"com.apple.news": kInfo,
        @"com.apple.Newsstand": kInfo,
        @"com.apple.Maps": kTravel,
        @"com.saurik.Cydia": kUtil
    };
}

static NSString *ALCategoryFromGenreID(NSInteger g) {
    if (g >= 7000 && g < 8000) return kGames;
    switch (g) {
        case 6005: return kSocial;
        case 6016: case 6011: case 6004: return kEntertain;
        case 6007: case 6000: case 6015: return kProd;
        case 6008: return kCreative;
        case 6009: case 6021: case 6018: case 6006: case 6017: return kInfo;
        case 6003: case 6010: return kTravel;
        case 6002: case 6001: case 6013: case 6020: case 6012: return kUtil;
        case 6014: return kGames;
        case 6024: case 6023: case 6022: return kShop;
    }
    return nil;
}

static BOOL ALHas(NSString *s, NSString *k) {
    return [s rangeOfString:k].location != NSNotFound;
}

static NSString *ALCategoryFromType(NSString *t) {
    t = [t lowercaseString];
    if (ALHas(t, @"games")) return kGames;
    if (ALHas(t, @"social")) return kSocial;
    if (ALHas(t, @"productivity") || ALHas(t, @"business") || ALHas(t, @"finance")) return kProd;
    if (ALHas(t, @"photo") || ALHas(t, @"graphics") || ALHas(t, @"video")) return kCreative;
    if (ALHas(t, @"entertainment") || ALHas(t, @"music") || ALHas(t, @"sports")) return kEntertain;
    if (ALHas(t, @"news") || ALHas(t, @"reference") || ALHas(t, @"education") || ALHas(t, @"books")) return kInfo;
    if (ALHas(t, @"travel") || ALHas(t, @"navigation")) return kTravel;
    if (ALHas(t, @"utilities") || ALHas(t, @"weather") || ALHas(t, @"health") ||
        ALHas(t, @"medical") || ALHas(t, @"lifestyle")) return kUtil;
    if (ALHas(t, @"shopping") || ALHas(t, @"food")) return kShop;
    return nil;
}

static NSString *ALResolveCategory(NSString *bid, NSString *path) {
    NSString *c = ALSystemMap()[bid];
    if (c) return c;
    if (path.length) {
        NSString *meta = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"iTunesMetadata.plist"];
        NSDictionary *md = [NSDictionary dictionaryWithContentsOfFile:meta];
        id g = md[@"genreId"];
        if ([g respondsToSelector:@selector(integerValue)]) {
            c = ALCategoryFromGenreID([g integerValue]);
            if (c) return c;
        }
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[path stringByAppendingPathComponent:@"Info.plist"]];
        NSString *t = info[@"LSApplicationCategoryType"];
        if ([t isKindOfClass:[NSString class]]) {
            c = ALCategoryFromType(t);
            if (c) return c;
        }
    }
    if ([bid hasPrefix:@"com.apple."]) return kUtil;
    return kOther;
}

// ---------------------------------------------------------------- Modèle
@interface ALApp : NSObject
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, strong) NSDate *installDate;
@property (nonatomic, strong) id icon;
@property (nonatomic, strong) UIImage *image;
- (UIImage *)iconImage;
@end

@implementation ALApp
- (UIImage *)iconImage {
    if (!_image && [self.icon respondsToSelector:@selector(generateIconImage:)]) {
        _image = [self.icon generateIconImage:2];
    }
    return _image;
}
@end

static NSArray *ALLoadApps(void) {
    NSMutableArray *out = [NSMutableArray array];
    id model = [(id)objc_getClass("SBIconController") sharedInstance];
    model = [model model];
    NSSet *leaf = [model respondsToSelector:@selector(leafIcons)] ? [model leafIcons] : nil;
    Class appIconClass = objc_getClass("SBApplicationIcon");
    NSMutableSet *seen = [NSMutableSet set];

    for (int pass = 0; pass < 2 && out.count == 0; pass++) {
        for (id icon in leaf) {
            if (appIconClass && ![icon isKindOfClass:appIconClass]) continue;
            if (pass == 0 && [model respondsToSelector:@selector(isIconVisible:)] &&
                ![model isIconVisible:icon]) continue;
            NSString *bid = [icon respondsToSelector:@selector(applicationBundleID)] ? [icon applicationBundleID] : nil;
            if (!bid.length || [seen containsObject:bid]) continue;
            [seen addObject:bid];

            id app = [icon respondsToSelector:@selector(application)] ? [icon application] : nil;
            NSString *name = [icon respondsToSelector:@selector(displayName)] ? [icon displayName] : nil;
            if (!name.length && [app respondsToSelector:@selector(displayName)]) name = [(SBApplication *)app displayName];
            if (!name.length) name = bid;
            NSString *path = [app respondsToSelector:@selector(path)] ? [(SBApplication *)app path] : nil;

            ALApp *a = [[ALApp alloc] init];
            a.bundleID = bid;
            a.name = name;
            a.icon = icon;
            a.category = ALResolveCategory(bid, path);
            if (path.length && ![path hasPrefix:@"/Applications"]) {
                NSDictionary *at = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
                a.installDate = at[NSFileCreationDate];
            }
            [out addObject:a];
        }
    }
    return [out sortedArrayUsingComparator:^NSComparisonResult(ALApp *x, ALApp *y) {
        return [x.name localizedCaseInsensitiveCompare:y.name];
    }];
}

// Sections : Suggestions, Ajouts récents, puis catégories (non vides).
static NSArray *ALBuildSections(NSArray *all) {
    NSMutableArray *sections = [NSMutableArray array];
    NSDictionary *counts = [[NSUserDefaults standardUserDefaults] dictionaryForKey:AL_COUNTS_KEY] ?: @{};

    NSArray *byUse = [all sortedArrayUsingComparator:^NSComparisonResult(ALApp *a, ALApp *b) {
        NSInteger ca = [counts[a.bundleID] integerValue], cb = [counts[b.bundleID] integerValue];
        if (ca != cb) return ca > cb ? NSOrderedAscending : NSOrderedDescending;
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    if (byUse.count) {
        [sections addObject:@{@"title": kSuggest,
                              @"apps": [byUse subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)4, byUse.count))]}];
    }

    NSArray *user = [all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id o, NSDictionary *b) {
        return ((ALApp *)o).installDate != nil;
    }]];
    if (!user.count) user = all;
    NSArray *rec = [user sortedArrayUsingComparator:^NSComparisonResult(ALApp *a, ALApp *b) {
        NSDate *da = a.installDate ?: [NSDate distantPast];
        NSDate *db = b.installDate ?: [NSDate distantPast];
        return [db compare:da];
    }];
    if (rec.count) {
        [sections addObject:@{@"title": kRecent,
                              @"apps": [rec subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)4, rec.count))]}];
    }

    for (NSString *cat in ALCategoryOrder()) {
        NSMutableArray *list = [NSMutableArray array];
        for (ALApp *a in all) if ([a.category isEqualToString:cat]) [list addObject:a];
        if (list.count) [sections addObject:@{@"title": cat, @"apps": list}];
    }
    return sections;
}

// ---------------------------------------------------------------- Vues : icône
@interface ALIconButton : UIControl
@property (nonatomic, strong) ALApp *app;
@property (nonatomic, strong) UIImageView *iv;
@property (nonatomic, strong) UILabel *label;
- (instancetype)initWithApp:(ALApp *)app showLabel:(BOOL)showLabel;
@end

@implementation ALIconButton
- (instancetype)initWithApp:(ALApp *)app showLabel:(BOOL)showLabel {
    if ((self = [super initWithFrame:CGRectZero])) {
        _app = app;
        _iv = [[UIImageView alloc] init];
        _iv.contentMode = UIViewContentModeScaleAspectFit;
        _iv.userInteractionEnabled = NO;
        UIImage *img = [app iconImage];
        if (img) {
            _iv.image = img;
        } else {
            _iv.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
            _iv.layer.masksToBounds = YES;
        }
        [self addSubview:_iv];
        if (showLabel) {
            _label = [[UILabel alloc] init];
            _label.font = [UIFont systemFontOfSize:11];
            _label.textColor = [UIColor whiteColor];
            _label.textAlignment = NSTextAlignmentCenter;
            _label.numberOfLines = 1;
            _label.text = app.name;
            _label.userInteractionEnabled = NO;
            [self addSubview:_label];
        }
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat lh = _label ? 16 : 0;
    CGFloat side = MIN(w, h - lh - (_label ? 4 : 0));
    _iv.frame = CGRectMake((w - side) / 2, 0, side, side);
    if (!_iv.image) _iv.layer.cornerRadius = side * 0.225;
    _label.frame = CGRectMake(0, side + 4, w, lh);
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.55 : 1.0;
}
@end

// Mini-grille 2x2 (4e case d'une carte quand la catégorie a plus de 4 apps)
@interface ALMiniGrid : UIControl
- (instancetype)initWithApps:(NSArray *)apps;
@end

@implementation ALMiniGrid {
    NSMutableArray *_views;
}
- (instancetype)initWithApps:(NSArray *)apps {
    if ((self = [super initWithFrame:CGRectZero])) {
        _views = [NSMutableArray array];
        for (ALApp *a in apps) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:[a iconImage]];
            iv.userInteractionEnabled = NO;
            iv.contentMode = UIViewContentModeScaleAspectFit;
            if (!iv.image) {
                iv.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
                iv.layer.masksToBounds = YES;
            }
            [self addSubview:iv];
            [_views addObject:iv];
        }
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, g = w * 0.10, s = (w - 3 * g) / 2;
    for (NSUInteger i = 0; i < _views.count; i++) {
        UIImageView *iv = _views[i];
        iv.frame = CGRectMake(g + (i % 2) * (s + g), g + (i / 2) * (s + g), s, s);
        if (!iv.image) iv.layer.cornerRadius = s * 0.225;
    }
}
@end

// ---------------------------------------------------------------- Vues : carte
typedef void (^ALLaunchBlock)(ALApp *app);
typedef void (^ALOpenBlock)(NSString *title, NSArray *apps);

@interface ALCardView : UIView
- (instancetype)initWithTitle:(NSString *)title apps:(NSArray *)apps
                       launch:(ALLaunchBlock)launch open:(ALOpenBlock)open;
@end

@implementation ALCardView {
    NSString *_title;
    NSArray *_apps;
    ALLaunchBlock _launch;
    ALOpenBlock _open;
    UIView *_glass;
    UILabel *_titleLabel;
    NSMutableArray *_cells;
}
- (instancetype)initWithTitle:(NSString *)title apps:(NSArray *)apps
                       launch:(ALLaunchBlock)launch open:(ALOpenBlock)open {
    if ((self = [super initWithFrame:CGRectZero])) {
        _title = [title copy];
        _apps = apps;
        _launch = [launch copy];
        _open = [open copy];
        _cells = [NSMutableArray array];

        _glass = [[UIView alloc] init];
        _glass.backgroundColor = [UIColor colorWithWhite:1 alpha:0.17];
        _glass.layer.cornerRadius = 22;
        _glass.layer.masksToBounds = YES;
        [self addSubview:_glass];
        [_glass addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openTapped)]];

        BOOL overflow = apps.count > 4;
        NSUInteger direct = overflow ? 3 : MIN((NSUInteger)4, apps.count);
        for (NSUInteger i = 0; i < direct; i++) {
            ALIconButton *b = [[ALIconButton alloc] initWithApp:apps[i] showLabel:NO];
            [b addTarget:self action:@selector(iconTapped:) forControlEvents:UIControlEventTouchUpInside];
            [_glass addSubview:b];
            [_cells addObject:b];
        }
        if (overflow) {
            NSArray *rest = [apps subarrayWithRange:NSMakeRange(3, MIN((NSUInteger)4, apps.count - 3))];
            ALMiniGrid *m = [[ALMiniGrid alloc] initWithApps:rest];
            [m addTarget:self action:@selector(openTapped) forControlEvents:UIControlEventTouchUpInside];
            [_glass addSubview:m];
            [_cells addObject:m];
        }

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont boldSystemFontOfSize:12];
        _titleLabel.textColor = [UIColor colorWithWhite:1 alpha:0.9];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.text = title;
        [self addSubview:_titleLabel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _glass.frame = CGRectMake(0, 0, w, w);
    CGFloat p = w * 0.09, cell = (w - 3 * p) / 2;
    for (NSUInteger i = 0; i < _cells.count; i++) {
        UIView *v = _cells[i];
        v.frame = CGRectMake(p + (i % 2) * (cell + p), p + (i / 2) * (cell + p), cell, cell);
    }
    _titleLabel.frame = CGRectMake(0, w + 6, w, 18);
}
- (void)iconTapped:(ALIconButton *)b {
    if (_launch) _launch(b.app);
}
- (void)openTapped {
    if (_open) _open(_title, _apps);
}
@end

// ---------------------------------------------------------------- Vue principale
@interface ALLibraryView : UIView <UITextFieldDelegate>
@end

@implementation ALLibraryView {
    UIVisualEffectView *_blur;
    UITextField *_search;
    UIButton *_close, *_back;
    UILabel *_titleLabel;
    UIScrollView *_cards, *_list;
    NSArray *_all, *_sections;
    NSMutableArray *_cardViews, *_listButtons;
    int _mode; // 0 catégories, 1 catégorie ouverte, 2 recherche
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
        _cardViews = [NSMutableArray array];
        _listButtons = [NSMutableArray array];

        _blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
        [self addSubview:_blur];

        _search = [[UITextField alloc] init];
        _search.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
        _search.layer.cornerRadius = 10;
        _search.textColor = [UIColor whiteColor];
        _search.font = [UIFont systemFontOfSize:16];
        _search.textAlignment = NSTextAlignmentCenter;
        _search.clearButtonMode = UITextFieldViewModeWhileEditing;
        _search.returnKeyType = UIReturnKeySearch;
        _search.autocorrectionType = UITextAutocorrectionTypeNo;
        _search.autocapitalizationType = UITextAutocapitalizationTypeNone;
        _search.delegate = self;
        _search.attributedPlaceholder = [[NSAttributedString alloc]
            initWithString:@"Bibliothèque d'apps"
                attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.6]}];
        [_search addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];
        [self addSubview:_search];

        _close = [UIButton buttonWithType:UIButtonTypeCustom];
        [_close setTitle:@"Fermer" forState:UIControlStateNormal];
        [_close setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _close.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_close];

        _back = [UIButton buttonWithType:UIButtonTypeCustom];
        [_back setTitle:@"‹ Retour" forState:UIControlStateNormal];
        [_back setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _back.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        [_back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
        _back.hidden = YES;
        [self addSubview:_back];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont boldSystemFontOfSize:20];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.hidden = YES;
        [self addSubview:_titleLabel];

        _cards = [[UIScrollView alloc] init];
        _cards.alwaysBounceVertical = YES;
        [self addSubview:_cards];

        _list = [[UIScrollView alloc] init];
        _list.alwaysBounceVertical = YES;
        _list.hidden = YES;
        [self addSubview:_list];

        [self reload];
    }
    return self;
}

- (void)reload {
    _all = ALLoadApps();
    _sections = ALBuildSections(_all);
    for (UIView *v in _cardViews) [v removeFromSuperview];
    [_cardViews removeAllObjects];

    __weak ALLibraryView *ws = self;
    ALLaunchBlock lb = ^(ALApp *a) { [ws launch:a]; };
    ALOpenBlock ob = ^(NSString *t, NSArray *as) { [ws openCategory:t apps:as]; };
    for (NSDictionary *s in _sections) {
        ALCardView *c = [[ALCardView alloc] initWithTitle:s[@"title"] apps:s[@"apps"] launch:lb open:ob];
        [_cards addSubview:c];
        [_cardViews addObject:c];
    }
    [self setNeedsLayout];
}

- (void)launch:(ALApp *)a {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *c = [[d dictionaryForKey:AL_COUNTS_KEY] mutableCopy] ?: [NSMutableDictionary dictionary];
    c[a.bundleID] = @([c[a.bundleID] integerValue] + 1);
    [d setObject:c forKey:AL_COUNTS_KEY];
    gGlyphReal = NO; // les icônes du bouton sont recalculées (suggestions)
    ALHide();
    [[UIApplication sharedApplication] launchApplicationWithIdentifier:a.bundleID suspended:NO];
}

- (void)closeTapped { ALHide(); }

- (void)backTapped {
    _search.text = @"";
    [_search resignFirstResponder];
    [self showCategories];
}

- (void)showCategories {
    _mode = 0;
    _cards.hidden = NO;
    _list.hidden = YES;
    _back.hidden = YES;
    _titleLabel.hidden = YES;
    [self setNeedsLayout];
}

- (void)populateList:(NSArray *)apps {
    for (UIView *v in _listButtons) [v removeFromSuperview];
    [_listButtons removeAllObjects];
    for (ALApp *a in apps) {
        ALIconButton *b = [[ALIconButton alloc] initWithApp:a showLabel:YES];
        [b addTarget:self action:@selector(listIconTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_list addSubview:b];
        [_listButtons addObject:b];
    }
    _list.contentOffset = CGPointZero;
    _cards.hidden = YES;
    _list.hidden = NO;
    [self setNeedsLayout];
}

- (void)listIconTapped:(ALIconButton *)b { [self launch:b.app]; }

- (void)openCategory:(NSString *)title apps:(NSArray *)apps {
    _mode = 1;
    NSArray *sorted = [apps sortedArrayUsingComparator:^NSComparisonResult(ALApp *x, ALApp *y) {
        return [x.name localizedCaseInsensitiveCompare:y.name];
    }];
    [self populateList:sorted];
    _titleLabel.text = title;
    _titleLabel.hidden = NO;
    _back.hidden = NO;
}

- (void)searchChanged {
    NSString *q = _search.text;
    if (!q.length) { [self showCategories]; return; }
    _mode = 2;
    NSMutableArray *res = [NSMutableArray array];
    for (ALApp *a in _all) {
        if ([a.name rangeOfString:q options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound) {
            [res addObject:a];
        }
    }
    [self populateList:res];
    _titleLabel.hidden = YES;
    _back.hidden = YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _blur.frame = self.bounds;

    CGFloat top = 30, sw = MIN(w - 180, 460);
    _search.frame = CGRectMake((w - sw) / 2, top, sw, 36);
    _close.frame = CGRectMake(w - 90, top, 76, 36);
    _back.frame = CGRectMake(10, top, 90, 36);
    _titleLabel.frame = CGRectMake(0, top + 46, w, 28);

    CGFloat y0 = (_mode == 1) ? top + 82 : top + 52;
    CGRect area = CGRectMake(0, y0, w, h - y0);
    _cards.frame = area;
    _list.frame = area;

    // cartes
    CGFloat m = 28, g = 24;
    int n = (w >= 900) ? 4 : (w >= 600 ? 3 : 2);
    CGFloat cw = MIN(floor((w - 2 * m - (n - 1) * g) / n), 220);
    CGFloat rowH = cw + 26 + g;
    CGFloat x0 = (w - (n * cw + (n - 1) * g)) / 2;
    for (NSUInteger i = 0; i < _cardViews.count; i++) {
        UIView *c = _cardViews[i];
        c.frame = CGRectMake(x0 + (i % n) * (cw + g), 8 + (i / n) * rowH, cw, cw + 26);
    }
    _cards.contentSize = CGSizeMake(w, 8 + ceil(_cardViews.count / (double)n) * rowH + 30);

    // liste (catégorie ouverte / recherche)
    CGFloat cellW = 104, cellH = 112;
    int cols = MAX(1, (int)((w - 40) / cellW));
    CGFloat lx = (w - cols * cellW) / 2;
    for (NSUInteger i = 0; i < _listButtons.count; i++) {
        UIView *b = _listButtons[i];
        b.frame = CGRectMake(lx + (i % cols) * cellW + 12, 8 + (i / cols) * cellH, 80, 96);
    }
    _list.contentSize = CGSizeMake(w, 8 + ceil(_listButtons.count / (double)cols) * cellH + 30);
}
@end

// ---------------------------------------------------------------- Affichage (dans le Dock)
// La bibliothèque est une vue posée juste AU-DESSUS du Dock, dans SpringBoard :
// le Dock et son bouton restent toujours visibles et utilisables.
static ALLibraryView *gView;

static void ALSyncFrame(UIView *dock) {
    UIView *host = dock.superview;
    if (!gView || !host || gView.superview != host) return;
    CGFloat H = CGRectGetMinY(dock.frame);
    if (H < 100) H = host.bounds.size.height - dock.bounds.size.height;
    gView.frame = CGRectMake(0, 0, host.bounds.size.width, H);
}

static void ALShow(void) {
    UIView *dock = gDock;
    UIView *host = dock.superview;
    if (gView || !dock || !host) return;
    gView = [[ALLibraryView alloc] initWithFrame:CGRectMake(0, 0, host.bounds.size.width, 100)];
    gView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host insertSubview:gView belowSubview:dock];
    ALSyncFrame(dock);
    gView.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ gView.alpha = 1; }];
}

static void ALHide(void) {
    if (!gView) return;
    ALLibraryView *v = gView;
    gView = nil;
    [v endEditing:YES];
    [UIView animateWithDuration:0.2 animations:^{ v.alpha = 0; }
                     completion:^(BOOL f) { [v removeFromSuperview]; }];
}

// ---------------------------------------------------------------- Bouton du Dock
@interface ALHelper : NSObject
+ (void)openLibrary;
@end
@implementation ALHelper
+ (void)openLibrary {
    if (gView) ALHide(); else ALShow();
}
@end

// Les 4 apps les plus utilisées (sinon les premières par nom).
static NSArray *ALTopApps(NSUInteger n) {
    NSArray *all = ALLoadApps();
    NSDictionary *counts = [[NSUserDefaults standardUserDefaults] dictionaryForKey:AL_COUNTS_KEY] ?: @{};
    NSArray *byUse = [all sortedArrayUsingComparator:^NSComparisonResult(ALApp *a, ALApp *b) {
        NSInteger ca = [counts[a.bundleID] integerValue], cb = [counts[b.bundleID] integerValue];
        if (ca != cb) return ca > cb ? NSOrderedAscending : NSOrderedDescending;
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return [byUse subarrayWithRange:NSMakeRange(0, MIN(n, byUse.count))];
}

// Pictogramme du bouton : une grille 2x2 de VRAIES icônes d'apps du SpringBoard.
static UIImage *ALDockGlyph(BOOL *real) {
    CGFloat S = 56, pad = 7, gap = 4, cell = (S - 2 * pad - gap) / 2;
    NSArray *apps = ALTopApps(4);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(S, S), NO, 0);
    [[UIColor colorWithWhite:1 alpha:0.28] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, S, S) cornerRadius:13] fill];
    for (int i = 0; i < 4; i++) {
        CGRect r = CGRectMake(pad + (i % 2) * (cell + gap), pad + (i / 2) * (cell + gap), cell, cell);
        UIImage *img = ((NSUInteger)i < apps.count) ? [(ALApp *)apps[i] iconImage] : nil;
        if (img) {
            CGContextRef c = UIGraphicsGetCurrentContext();
            CGContextSaveGState(c);
            [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:cell * 0.225] addClip];
            [img drawInRect:r];
            CGContextRestoreGState(c);
        } else {
            [[UIColor colorWithWhite:1 alpha:0.30] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:cell * 0.225] fill];
        }
    }
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (real) *real = (apps.count >= 4);
    return out;
}

// Liste d'icônes du Dock (pour lui laisser la place du bouton).
static UIView *ALDockListView(UIView *dock) {
    for (NSString *k in @[@"iconListView", @"_iconListView"]) {
        @try {
            id v = [dock valueForKey:k];
            if ([v isKindOfClass:[UIView class]]) return (UIView *)v;
        } @catch (NSException *e) {}
    }
    return nil;
}

%hook SBDockView
- (void)layoutSubviews {
    %orig;
    // Sur iPhone le Dock est plein (4 icônes) : le bouton n'est ajouté que sur iPad.
    if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPad) return;

    UIView *dock = (UIView *)self;
    gDock = dock;

    CGFloat s = 56;
    CGFloat x = dock.bounds.size.width - s - 20;
    CGFloat y = (dock.bounds.size.height - s) / 2;

    // Laisse la place du bouton : les icônes du Dock ne passent plus dessous.
    UIView *list = ALDockListView(dock);
    if (list) {
        CGFloat limit = x - 16;
        if (CGRectGetMaxX(list.frame) > limit) {
            CGRect f = list.frame;
            f.size.width = MAX(120, limit - f.origin.x);
            list.frame = f;
            if ([list respondsToSelector:@selector(layoutIconsNow)]) {
                [list performSelector:@selector(layoutIconsNow)];
            }
        }
    }

    UIButton *b = (UIButton *)[dock viewWithTag:AL_BTN_TAG];
    UIView *sep = [dock viewWithTag:AL_BTN_TAG + 1];
    if (!b) {
        b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = AL_BTN_TAG;
        b.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [b addTarget:[ALHelper class] action:@selector(openLibrary) forControlEvents:UIControlEventTouchUpInside];
        [dock addSubview:b];

        sep = [[UIView alloc] init];
        sep.tag = AL_BTN_TAG + 1;
        sep.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        sep.backgroundColor = [UIColor colorWithWhite:1 alpha:0.35];
        sep.userInteractionEnabled = NO;
        [dock addSubview:sep];
        gGlyphReal = NO;
    }
    if (!gGlyphReal) {
        BOOL real = NO;
        [b setImage:ALDockGlyph(&real) forState:UIControlStateNormal];
        gGlyphReal = real;
    }
    b.frame = CGRectMake(x, y, s, s);
    sep.frame = CGRectMake(x - 12, y + 6, 1, s - 12);
    [dock bringSubviewToFront:sep];
    [dock bringSubviewToFront:b];

    ALSyncFrame(dock);
}
%end

// Ferme la bibliothèque quand on lance une app depuis le Dock / l'écran d'accueil
%hook SBIconController
- (void)iconTapped:(id)icon {
    ALHide();
    %orig;
}
// Bouton Home sur l'écran d'accueil : si la bibliothèque est ouverte, on la ferme
// (et on consomme l'appui pour ne pas changer de page en plus).
- (BOOL)handleHomeButtonTap {
    if (gView) { ALHide(); return YES; }
    return %orig;
}
%end

// Bouton Home : même comportement selon la version d'iOS (8/9 puis 10)
%hook SBUIController
- (BOOL)clickedMenuButton {
    if (gView) { ALHide(); return YES; }
    return %orig;
}
- (void)handleHomeButtonSinglePressUp {
    if (gView) { ALHide(); return; }
    %orig;
}
%end
