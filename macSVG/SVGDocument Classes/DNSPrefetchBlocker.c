//
//  DNSPrefetchBlocker.c
//  macSVG
//
//  Stops WebKit from looking up a host name because of <link rel="dns-prefetch">.
//
//  A script can put data in such a name, which then leaves the Mac although the request itself
//  was never made.  The delegates of WebView are not asked, and setDNSPrefetchingEnabled: does
//  nothing.  So this replaces the function that WebKit calls with the name, and passes on a
//  numeric address instead, which needs no lookup.
//
//  dyld only applies an __interpose section in a library that is loaded at launch, not in the main
//  program.  That is why this file is a library of its own, libMacSVGDNSPrefetchBlocker.dylib.
//

#include <Network/Network.h>
#include <dlfcn.h>
#include <string.h>

// Downloads do not come here from WebCore, and nothing can connect to port 0, so this is only
// true for WebCore's DNSResolveQueue.
static bool isPrefetch(const void * caller, const char * port)
{
    Dl_info info;
    if (port == NULL || strcmp(port, "0") != 0 || dladdr(caller, &info) == 0 || info.dli_fname == NULL)
    {
        return false;
    }
    const char * name = strrchr(info.dli_fname, '/');
    return name != NULL && strcmp(name, "/WebCore") == 0;
}

static nw_endpoint_t createHostWithoutPrefetch(const char * hostname, const char * port)
{
    if (isPrefetch(__builtin_return_address(0), port))
    {
        hostname = "127.0.0.1";
    }
    return nw_endpoint_create_host(hostname, port);     // not replaced within this library
}

__attribute__((used, section("__DATA,__interpose")))
static const struct
{
    const void * replacement;
    const void * original;
} interposed = {(const void *)createHostWithoutPrefetch, (const void *)nw_endpoint_create_host};
