#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
// Loads each original nib in a 64-bit process. Unknown custom classes are created on the fly as subclasses of the nib's own fallback.
static NSMutableSet *missing; 
@interface D:NSObject<NSKeyedUnarchiverDelegate>@end
@implementation D
@end
static Class (*orig)(id,SEL,NSString*);
@interface Any:NSObject@end
@implementation Any
- (void)setValue:(id)v forUndefinedKey:(NSString*)k{}
- (id)valueForUndefinedKey:(NSString*)k{return nil;}
@end
int main(int c,char**v){@autoreleasepool{[NSApplication sharedApplication];
 NSString*dir=@(v[1]);
 for(NSString*f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil]){ if(![f hasSuffix:@".nib"])continue;
  NSDictionary*p=[NSDictionary dictionaryWithContentsOfFile:[dir stringByAppendingPathComponent:f]];
  NSMutableSet*cl=[NSMutableSet set];
  for(id o in p[@"$objects"]) if([o isKindOfClass:NSString.class]&&([o hasPrefix:@"MX"]||[o hasPrefix:@"MA"])&&[o rangeOfString:@"^M[XA][A-Z][A-Za-z0-9]+$" options:NSRegularExpressionSearch].length)[cl addObject:o];
  NSNib*n=[[NSNib alloc] initWithNibData:[NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:f]] bundle:[NSBundle bundleWithPath:[[dir stringByDeletingLastPathComponent] stringByDeletingLastPathComponent]]];
  NSArray*top=nil; NSString*err=@"ok"; BOOL ok=NO;
  @try{ ok=[n instantiateWithOwner:[Any new] topLevelObjects:&top]; }@catch(NSException*e){err=e.reason;}
  NSString*sz=@""; for(id t in top) if([t isKindOfClass:NSView.class]) sz=[sz stringByAppendingFormat:@"%@ ",NSStringFromSize([t frame].size)]; else if([t isKindOfClass:NSWindow.class]) sz=[sz stringByAppendingFormat:@"win%@ ",NSStringFromSize([t frame].size)];
  printf("%s load=%d %s %s | %s\n",f.UTF8String,ok,sz.UTF8String,[err substringToIndex:MIN(140,err.length)].UTF8String,[[cl.allObjects sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","].UTF8String);
 }}return 0;}
