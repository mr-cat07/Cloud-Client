#import "CloudsClient.h"
#import "CloudsClientInstallViewController.h"
#import "ModrinthAPI.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface CloudsClientInstallViewController()
@property(nonatomic) NSArray<NSDictionary *> *catalog;
@property(nonatomic) NSMutableSet<NSString *> *selectedSlugs;
@property(nonatomic) NSArray<NSString *> *versions;
@property(nonatomic) NSString *selectedVersion;
@end

@implementation CloudsClientInstallViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Install Clouds Client";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(actionClose)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"Install" style:UIBarButtonItemStyleDone target:self action:@selector(actionInstall)];
    self.navigationItem.rightBarButtonItem.enabled = NO;

    self.catalog = CloudsClient.catalog;
    self.selectedSlugs = [NSMutableSet new];
    for (NSDictionary *mod in self.catalog) {
        if ([mod[@"defaultOn"] boolValue]) {
            [self.selectedSlugs addObject:mod[@"slug"]];
        }
    }

    // Fetching the version list blocks on the network, so keep it off the main thread
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSArray *versions = CloudsClient.supportedMinecraftVersions;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (versions.count == 0) {
                showDialog(localize(@"Error", nil), @"Could not load the list of Minecraft versions. Check your internet connection.");
                return;
            }
            self.versions = versions;
            self.selectedVersion = versions.firstObject;
            self.navigationItem.rightBarButtonItem.enabled = YES;
            [self.tableView reloadData];
        });
    });
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)actionInstall {
    NSMutableArray *slugs = [NSMutableArray new];
    for (NSDictionary *mod in self.catalog) {
        if ([self.selectedSlugs containsObject:mod[@"slug"]]) {
            [slugs addObject:mod[@"slug"]];
        }
    }
    NSDictionary *detail = [CloudsClient installDetailForVersion:self.selectedVersion modSlugs:slugs];
    [self actionClose];
    // LauncherNavigationController listens for this notification and shows download progress
    [[ModrinthAPI new] installModpackFromDetail:detail atIndex:0];
}

- (void)modSwitchChanged:(UISwitch *)sender {
    NSString *slug = self.catalog[sender.tag][@"slug"];
    if (sender.isOn) {
        [self.selectedSlugs addObject:slug];
    } else {
        [self.selectedSlugs removeObject:slug];
    }
}

#pragma mark UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Minecraft version" : @"Included mods";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 1 ? @"Mods are downloaded from Modrinth for the selected version and kept in their own game folder. Mods that are not available for a version are skipped." : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : self.catalog.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    if (indexPath.section == 0) {
        cell.textLabel.text = self.selectedVersion ?: @"Loading...";
        cell.detailTextLabel.text = @"Tap to change";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    NSDictionary *mod = self.catalog[indexPath.row];
    cell.textLabel.text = mod[@"title"];
    cell.detailTextLabel.text = mod[@"summary"];
    cell.detailTextLabel.numberOfLines = 0;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UISwitch *toggle = [UISwitch new];
    toggle.tag = indexPath.row;
    toggle.on = [self.selectedSlugs containsObject:mod[@"slug"]];
    toggle.enabled = ![mod[@"required"] boolValue];
    [toggle addTarget:self action:@selector(modSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 0 || self.versions.count == 0) {
        return;
    }

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Minecraft version"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSUInteger shown = MIN(self.versions.count, 20);
    for (NSUInteger i = 0; i < shown; i++) {
        NSString *version = self.versions[i];
        [sheet addAction:[UIAlertAction actionWithTitle:version style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            self.selectedVersion = version;
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

@end
