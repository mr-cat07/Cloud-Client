#import <UIKit/UIKit.h>
#import "CloudsClient.h"
#import "FabricUtils.h"
#import "MinecraftResourceDownloadTask.h"
#import "modpack/ModpackAPI.h"
#import "PLProfiles.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@implementation CloudsClient

+ (NSArray<NSDictionary *> *)catalog {
    return @[
        @{@"slug": @"fabric-api", @"title": @"Fabric API",
          @"summary": @"Required by most Fabric mods.",
          @"required": @YES, @"defaultOn": @YES},
        @{@"slug": @"modmenu", @"title": @"Mod Menu",
          @"summary": @"In-game menu to view, configure and manage installed mods.",
          @"required": @YES, @"defaultOn": @YES},
        @{@"slug": @"lithium", @"title": @"Lithium",
          @"summary": @"Optimizes game logic, physics and AI without changing gameplay.",
          @"required": @NO, @"defaultOn": @YES},
        @{@"slug": @"ferrite-core", @"title": @"FerriteCore",
          @"summary": @"Reduces memory usage, important on devices with limited RAM.",
          @"required": @NO, @"defaultOn": @YES},
        @{@"slug": @"modernfix", @"title": @"ModernFix",
          @"summary": @"Faster startup, lower memory use and many performance fixes.",
          @"required": @NO, @"defaultOn": @YES},
        @{@"slug": @"entityculling", @"title": @"Entity Culling",
          @"summary": @"Skips rendering entities that are not visible.",
          @"required": @NO, @"defaultOn": @YES},
        @{@"slug": @"immediatelyfast", @"title": @"ImmediatelyFast",
          @"summary": @"Speeds up immediate-mode rendering such as the HUD and GUI.",
          @"required": @NO, @"defaultOn": @YES},
        @{@"slug": @"sodium", @"title": @"Sodium (experimental)",
          @"summary": @"Rendering engine rewrite. Needs a modern OpenGL renderer and may crash with GL4ES. Off by default.",
          @"required": @NO, @"defaultOn": @NO}
    ];
}

+ (ModpackAPI *)apiWithBase:(NSString *)base {
    return [[ModpackAPI alloc] initWithURL:base];
}

+ (NSArray<NSString *> *)supportedMinecraftVersions {
    NSArray *games = [[self apiWithBase:@"https://meta.fabricmc.net/v2"] getEndpoint:@"versions/game" params:nil];
    NSMutableArray<NSString *> *result = [NSMutableArray new];
    if (![games isKindOfClass:NSArray.class]) {
        return result;
    }
    for (NSDictionary *game in games) {
        if ([game[@"stable"] boolValue]) {
            [result addObject:game[@"version"]];
        }
    }
    return result;
}

+ (NSDictionary *)installDetailForVersion:(NSString *)mcVersion modSlugs:(NSArray<NSString *> *)slugs {
    return @{
        @"cloudsClient": @YES,
        @"mcVersion": mcVersion,
        @"mods": slugs
    };
}

+ (UIImage *)scaledLogo {
    UIImage *logo = [UIImage imageNamed:@"AppLogo-Vector"];
    if (!logo) {
        return nil;
    }
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(64, 64)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [logo drawInRect:CGRectMake(0, 0, 64, 64)];
    }];
}

+ (void)installWithDownloader:(MinecraftResourceDownloadTask *)downloader detail:(NSDictionary *)detail {
    NSString *mc = detail[@"mcVersion"];
    NSArray<NSString *> *wantedSlugs = detail[@"mods"];

    // 1. Find the newest stable Fabric loader for this Minecraft version
    NSArray *loaders = [[self apiWithBase:@"https://meta.fabricmc.net/v2"]
        getEndpoint:[@"versions/loader/" stringByAppendingString:mc] params:nil];
    NSString *loaderVersion = nil;
    if ([loaders isKindOfClass:NSArray.class]) {
        for (NSDictionary *entry in loaders) {
            if ([entry[@"loader"][@"stable"] boolValue]) {
                loaderVersion = entry[@"loader"][@"version"];
                break;
            }
        }
        if (!loaderVersion) {
            loaderVersion = [loaders.firstObject[@"loader"] objectForKey:@"version"];
        }
    }
    if (!loaderVersion) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"Fabric does not support Minecraft %@ yet.", mc]];
        return;
    }

    // 2. Resolve each selected mod on Modrinth
    ModpackAPI *modrinth = [self apiWithBase:@"https://api.modrinth.com/v2"];
    NSString *name = [NSString stringWithFormat:@"Clouds %@", mc];
    NSString *dirName = [NSString stringWithFormat:@"clouds-%@", mc];
    NSString *destPath = [NSString stringWithFormat:@"%s/custom_gamedir/%@", getenv("GAME_DIR"), dirName];

    NSMutableArray<NSDictionary *> *downloads = [NSMutableArray new];
    NSMutableArray<NSString *> *missing = [NSMutableArray new];
    for (NSDictionary *mod in self.catalog) {
        if (![wantedSlugs containsObject:mod[@"slug"]]) {
            continue;
        }
        NSDictionary *params = @{
            @"loaders": @"[\"fabric\"]",
            @"game_versions": [NSString stringWithFormat:@"[\"%@\"]", mc]
        };
        NSArray *versions = [modrinth getEndpoint:[NSString stringWithFormat:@"project/%@/version", mod[@"slug"]] params:params];
        NSDictionary *file = nil;
        if ([versions isKindOfClass:NSArray.class] && versions.count > 0) {
            NSArray *files = versions.firstObject[@"files"];
            for (NSDictionary *candidate in files) {
                if ([candidate[@"primary"] boolValue]) {
                    file = candidate;
                    break;
                }
            }
            file = file ?: files.firstObject;
        }
        if (!file) {
            if ([mod[@"required"] boolValue]) {
                [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"%@ is not available for Minecraft %@ yet. Try another version.", mod[@"title"], mc]];
                return;
            }
            [missing addObject:mod[@"title"]];
            continue;
        }
        [downloads addObject:file];
    }

    // 3. Fabric profile json
    NSString *versionId = [NSString stringWithFormat:@"fabric-loader-%@-%@", loaderVersion, mc];
    NSString *jsonURL = [NSString stringWithFormat:FabricUtils.endpoints[@"Fabric"][@"json"], mc, loaderVersion];
    NSString *jsonPath = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), versionId];
    NSURLSessionDownloadTask *jsonTask = [downloader createDownloadTask:jsonURL size:0 sha:nil altName:nil toPath:jsonPath];
    [jsonTask resume];

    // 4. Mods
    for (NSDictionary *file in downloads) {
        NSString *url = file[@"url"];
        NSString *modPath = [destPath stringByAppendingPathComponent:
            [NSString stringWithFormat:@"mods/%@", file[@"filename"] ?: url.lastPathComponent]];
        NSUInteger size = [file[@"size"] unsignedLongLongValue];
        NSString *sha = file[@"hashes"][@"sha1"];
        NSURLSessionDownloadTask *task = [downloader createDownloadTask:url size:size sha:sha altName:nil toPath:modPath];
        if (task) {
            [task resume];
        } else if (downloader.progress.cancelled) {
            return;
        }
    }

    // 5. Create and select the profile
    UIImage *icon = [self scaledLogo];
    NSString *iconValue = icon
        ? [NSString stringWithFormat:@"data:image/png;base64,%@", [UIImagePNGRepresentation(icon) base64EncodedStringWithOptions:0]]
        : FabricUtils.endpoints[@"Fabric"][@"icon"];
    PLProfiles.current.profiles[name] = @{
        @"gameDir": [NSString stringWithFormat:@"./custom_gamedir/%@", dirName],
        @"name": name,
        @"lastVersionId": versionId,
        @"icon": iconValue
    }.mutableCopy;
    PLProfiles.current.selectedProfileName = name;

    if (missing.count > 0) {
        showDialog(@"Some mods were skipped",
            [NSString stringWithFormat:@"Not available for Minecraft %@ yet: %@", mc, [missing componentsJoinedByString:@", "]]);
    }
}

@end
