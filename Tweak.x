#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

#define PREF_DOMAIN CFSTR("com.example.siripatched")

static NSString *pref(NSString *key, NSString *def) {
    CFPreferencesAppSynchronize(PREF_DOMAIN);
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key, PREF_DOMAIN);
    return ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) ? v : def;
}

// Construit la requête selon le fournisseur choisi dans Réglages
static NSURLRequest *buildRequest(NSString *q) {
    NSString *prov  = pref(@"provider", @"openai");
    NSString *key   = pref(@"apiKey", @"");
    NSString *base  = pref(@"baseURL", @"");
    NSString *model = pref(@"model", @"");
    NSString *sys   = @"Tu es un assistant vocal. Réponds en français, en 1 à 3 phrases courtes.";
    NSURL *url; NSDictionary *body; NSMutableDictionary *hdr = [@{@"Content-Type": @"application/json"} mutableCopy];

    if ([prov isEqualToString:@"anthropic"]) {
        url = [NSURL URLWithString:@"https://api.anthropic.com/v1/messages"];
        hdr[@"x-api-key"] = key;
        hdr[@"anthropic-version"] = @"2023-06-01";
        body = @{@"model": model.length ? model : @"claude-haiku-5-5", @"max_tokens": @300,
                 @"system": sys, @"messages": @[@{@"role": @"user", @"content": q}]};
    } else if ([prov isEqualToString:@"gemini"]) {
        NSString *m = model.length ? model : @"gemini-2.0-flash";
        url = [NSURL URLWithString:[NSString stringWithFormat:
            @"https://generativelanguage.googleapis.com/v1beta/models/%@:generateContent?key=%@", m, key]];
        body = @{@"systemInstruction": @{@"parts": @[@{@"text": sys}]},
                 @"contents": @[@{@"role": @"user", @"parts": @[@{@"text": q}]}]};
    } else { // "openai" = format OpenAI, compatible avec OpenRouter, Groq, Mistral, DeepSeek, etc.
        NSString *b = base.length ? base : @"https://api.openai.com/v1";
        while ([b hasSuffix:@"/"]) b = [b substringToIndex:b.length - 1];
        url = [NSURL URLWithString:[b stringByAppendingString:@"/chat/completions"]];
        if (key.length) hdr[@"Authorization"] = [@"Bearer " stringByAppendingString:key];
        body = @{@"model": model.length ? model : @"gpt-4o-mini", @"max_tokens": @300,
                 @"messages": @[@{@"role": @"system", @"content": sys}, @{@"role": @"user", @"content": q}]};
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 30;
    req.allHTTPHeaderFields = hdr;
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    return req;
}

static NSString *parseReply(NSData *d, NSError *e) {
    if (!d) return [NSString stringWithFormat:@"Erreur réseau : %@", e.localizedDescription];
    id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    if (![j isKindOfClass:[NSDictionary class]]) return @"Réponse illisible du serveur.";
    NSString *t = nil;
    @try {
        if (j[@"choices"])        t = j[@"choices"][0][@"message"][@"content"];          // format OpenAI
        else if (j[@"content"])   t = j[@"content"][0][@"text"];                         // Anthropic
        else if (j[@"candidates"]) t = j[@"candidates"][0][@"content"][@"parts"][0][@"text"]; // Gemini
    } @catch (NSException *ex) {}
    if ([t isKindOfClass:[NSString class]] && t.length) return t;
    id err = j[@"error"];
    if ([err isKindOfClass:[NSDictionary class]] && err[@"message"]) return [NSString stringWithFormat:@"Erreur API : %@", err[@"message"]];
    return @"Aucune réponse de l'API.";
}

@interface SiriPatchedWindow : UIWindow <UITextFieldDelegate, AVSpeechSynthesizerDelegate>
@property (nonatomic, strong) UIView *content;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UITextField *field;
@property (nonatomic, strong) NSArray *waves;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, strong) AVSpeechSynthesizer *tts;
@property (nonatomic, assign) CGFloat phase, amp, targetAmp;
+ (instancetype)shared;
- (void)present;
- (void)dismiss;
@end

@implementation SiriPatchedWindow

+ (instancetype)shared {
    static SiriPatchedWindow *w;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ w = [[SiriPatchedWindow alloc] initWithFrame:[UIScreen mainScreen].bounds]; });
    return w;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.windowLevel = UIWindowLevelAlert + 100;
        self.backgroundColor = [UIColor clearColor];
        self.hidden = YES;
        self.tts = [[AVSpeechSynthesizer alloc] init];
        self.tts.delegate = self;

        // Fond sombre (plan B léger, sans flou : l'iPad 2 est lent)
        self.content = [[UIView alloc] initWithFrame:f];
        self.content.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.92];
        self.content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:self.content];

        self.label = [[UILabel alloc] initWithFrame:CGRectMake(40, 90, f.size.width - 80, 200)];
        self.label.textColor = [UIColor whiteColor];
        self.label.font = [UIFont fontWithName:@"HelveticaNeue-Light" size:26];
        self.label.numberOfLines = 0;
        self.label.textAlignment = NSTextAlignmentCenter;
        self.label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self.content addSubview:self.label];

        // Ondes colorées
        NSMutableArray *ws = [NSMutableArray array];
        NSArray *cols = @[[UIColor colorWithRed:0.35 green:0.75 blue:1 alpha:0.9],
                          [UIColor colorWithRed:0.55 green:0.45 blue:1 alpha:0.7],
                          [UIColor colorWithWhite:1 alpha:0.5]];
        for (UIColor *c in cols) {
            CAShapeLayer *l = [CAShapeLayer layer];
            l.strokeColor = c.CGColor;
            l.fillColor = nil;
            l.lineWidth = 2.5;
            [self.content.layer addSublayer:l];
            [ws addObject:l];
        }
        self.waves = ws;

        // Champ texte (étape « cerveau » avant le micro)
        self.field = [[UITextField alloc] initWithFrame:CGRectMake(40, f.size.height - 90, f.size.width - 80, 44)];
        self.field.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        self.field.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
        self.field.textColor = [UIColor whiteColor];
        self.field.layer.cornerRadius = 10;
        self.field.returnKeyType = UIReturnKeySend;
        self.field.delegate = self;
        self.field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"  Écris ta question…"
            attributes:@{NSForegroundColorAttributeName:[UIColor colorWithWhite:1 alpha:0.5]}];
        [self.content addSubview:self.field];

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(f.size.width - 70, 30, 50, 40);
        close.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [close setTitle:@"✕" forState:UIControlStateNormal];
        [close setTintColor:[UIColor whiteColor]];
        [close addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [self.content addSubview:close];
    }
    return self;
}

- (void)present {
    self.label.text = @"Que puis-je faire pour vous ?";
    self.field.text = @"";
    self.targetAmp = 0.15;
    self.hidden = NO;
    [self makeKeyAndVisible];
    self.content.alpha = 0;
    self.content.transform = CGAffineTransformMakeTranslation(0, 60);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0.5
                        options:0 animations:^{
        self.content.alpha = 1;
        self.content.transform = CGAffineTransformIdentity;
    } completion:^(BOOL f){ [self.field becomeFirstResponder]; }];
    if (!self.link) {
        self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
        [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
}

- (void)dismiss {
    [self.tts stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [self.field resignFirstResponder];
    [self.link invalidate]; self.link = nil;
    [UIView animateWithDuration:0.25 animations:^{ self.content.alpha = 0; }
                     completion:^(BOOL f){ self.hidden = YES; }];
}

- (void)tick {
    self.phase += 0.12;
    self.amp += (self.targetAmp - self.amp) * 0.1;
    CGFloat w = self.bounds.size.width;
    CGFloat midY = self.bounds.size.height * 0.62;
    for (NSInteger i = 0; i < 3; i++) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        for (CGFloat x = 0; x <= w; x += 4) {
            CGFloat n = x / w;
            CGFloat env = sin(n * M_PI);
            CGFloat y = midY + sin(n * 2 * M_PI * (1 + i * 0.5) + self.phase * (1 + i * 0.4)) * self.amp * 70 * env;
            if (x == 0) [p moveToPoint:CGPointMake(x, y)]; else [p addLineToPoint:CGPointMake(x, y)];
        }
        ((CAShapeLayer *)self.waves[i]).path = p.CGPath;
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    NSString *q = tf.text;
    if (q.length == 0) return NO;
    tf.text = @"";
    [tf resignFirstResponder];
    self.label.text = q;
    self.targetAmp = 0.4;   // « réfléchit »

    if ([pref(@"apiKey", @"") length] == 0 && [pref(@"baseURL", @"") length] == 0) {
        self.label.text = @"Ajoute ta clé API dans Réglages → Siri Patched.";
        self.targetAmp = 0.15;
        return NO;
    }
    [[[NSURLSession sharedSession] dataTaskWithRequest:buildRequest(q) completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSString *reply = parseReply(d, e);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.label.text = reply;
            AVSpeechUtterance *u = [AVSpeechUtterance speechUtteranceWithString:reply];
            u.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"fr-FR"];
            u.rate = 0.48;
            [self.tts speakUtterance:u];
        });
    }] resume];
    return NO;
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)s willSpeakRangeOfSpeechString:(NSRange)r utterance:(AVSpeechUtterance *)u {
    self.targetAmp = 0.5 + (arc4random_uniform(50) / 100.0);
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)s didFinishSpeechUtterance:(AVSpeechUtterance *)u {
    self.targetAmp = 0.15;
}

@end

@interface SBHomeHardwareButtonActions : NSObject
- (void)performLongPressActions;
@end

// Appui long sur Home : remplace Voice Control par notre interface
%hook SBHomeHardwareButtonActions
- (void)performLongPressActions {
    dispatch_async(dispatch_get_main_queue(), ^{ [[SiriPatchedWindow shared] present]; });
}
%end
