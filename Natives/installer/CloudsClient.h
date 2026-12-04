#import <Foundation/Foundation.h>

@class MinecraftResourceDownloadTask;

/**
 Clouds Client: a Fabric profile preconfigured with Mod Menu and a set of
 performance mods, resolved from Modrinth for the chosen Minecraft version.
 */
@interface CloudsClient : NSObject

/// Catalog of bundled mods. Each entry: slug, title, summary, required (BOOL), defaultOn (BOOL).
+ (NSArray<NSDictionary *> *)catalog;

/// Releases that Fabric supports (newest first), fetched synchronously. Call off the main thread.
+ (NSArray<NSString *> *)supportedMinecraftVersions;

/// Detail dictionary understood by -[MinecraftResourceDownloadTask downloadModpackFromAPI:detail:atIndex:].
+ (NSDictionary *)installDetailForVersion:(NSString *)mcVersion modSlugs:(NSArray<NSString *> *)slugs;

/// Runs on a background queue: installs Fabric, downloads the mods and creates the profile.
+ (void)installWithDownloader:(MinecraftResourceDownloadTask *)downloader detail:(NSDictionary *)detail;

@end
