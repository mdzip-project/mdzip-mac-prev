// A Spotlight importer is a CFPlugIn: a COM object with one method of its own, which gives a
// file's attributes. This is that object; Import.swift does the work.
#include "PlugIn.h"
#include <CoreServices/CoreServices.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>

// CFPlugInFactories in Importer/Info.plist has the same id.
#define FACTORY_ID "6B0E3C52-9F1D-4C7A-8E64-2D5A71B9C0F3"

extern bool MDZipImport(CFURLRef url, CFMutableDictionaryRef attributes);

typedef struct {
    MDImporterURLInterfaceStruct *interface;
    CFUUIDRef factory;
    atomic_uint references;
} Importer;

static ULONG retain(void *self) { return atomic_fetch_add(&((Importer *)self)->references, 1) + 1; }

static ULONG release(void *self) {
    Importer *importer = self;
    ULONG left = atomic_fetch_sub(&importer->references, 1) - 1;
    if (left == 0) {
        CFPlugInRemoveInstanceForFactory(importer->factory);
        CFRelease(importer->factory);
        free(importer);
    }
    return left;
}

static HRESULT query(void *self, REFIID wanted, LPVOID *result) {
    CFUUIDRef id = CFUUIDCreateFromUUIDBytes(kCFAllocatorDefault, wanted);
    bool known = CFEqual(id, kMDImporterURLInterfaceID) || CFEqual(id, IUnknownUUID);
    CFRelease(id);
    *result = known ? self : NULL;
    if (!known) return E_NOINTERFACE;
    retain(self);
    return S_OK;
}

static Boolean import(void *self, CFMutableDictionaryRef attributes, CFStringRef type, CFURLRef url) {
    return MDZipImport(url, attributes);
}

static MDImporterURLInterfaceStruct interface = { NULL, query, retain, release, import };

void *MDZipImporterFactory(CFAllocatorRef allocator, CFUUIDRef type) {
    if (!CFEqual(type, kMDImporterTypeID)) return NULL;
    Importer *importer = calloc(1, sizeof *importer);
    if (!importer) return NULL;
    importer->interface = &interface;
    importer->factory = CFUUIDCreateFromString(kCFAllocatorDefault, CFSTR(FACTORY_ID));
    atomic_init(&importer->references, 1);
    CFPlugInAddInstanceForFactory(importer->factory);
    return importer;
}
