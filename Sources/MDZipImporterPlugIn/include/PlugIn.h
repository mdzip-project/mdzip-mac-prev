#include <CoreFoundation/CoreFoundation.h>

// The function Importer/Info.plist names. Spotlight calls it for the plug-in.
void *MDZipImporterFactory(CFAllocatorRef allocator, CFUUIDRef type);
