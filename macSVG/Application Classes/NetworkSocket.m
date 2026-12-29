//
//  NetworkSocket.m
//  macSVG
//

#import "NetworkSocket.h"
#import "macSVG-Swift.h"

#include <sys/socket.h>
#include <netdb.h>
#include <poll.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>

// These calls run on the main thread, so the limits are short.
static const NSTimeInterval kConnectTimeLimit = 10.0;
static const NSTimeInterval kSessionTimeLimit = 10.0;

static void setError(NSError ** error, NSInteger code, NSString * message)
{
    if (error != NULL)
    {
        *error = [NSError errorWithDomain:@"MacSVGNetworkError" code:code
                userInfo:@{NSLocalizedDescriptionKey: message}];
    }
}

// ================================================================

// The name lookup has no time limit of its own, so it runs on another thread.
static struct addrinfo * copyAddresses(NSString * host, NSString * port, int * lookupError)
{
    __block struct addrinfo * addresses = NULL;
    __block int result = EAI_AGAIN;
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        struct addrinfo hints = {0};
        hints.ai_family = AF_UNSPEC;
        hints.ai_socktype = SOCK_STREAM;
        result = getaddrinfo(host.UTF8String, port.UTF8String, &hints, &addresses);
        dispatch_semaphore_signal(finished);
    });
    
    dispatch_time_t limit = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kConnectTimeLimit * NSEC_PER_SEC));
    if (dispatch_semaphore_wait(finished, limit) != 0)
    {
        *lookupError = EAI_AGAIN;
        return NULL;
    }
    
    *lookupError = result;
    return (result == 0) ? addresses : NULL;
}

// ================================================================

// Returns a connected socket, or -1 with the reason in failure.
static int connectToAddress(const struct addrinfo * address, NSTimeInterval timeLimit, int * failure)
{
    int sock = socket(address->ai_family, address->ai_socktype, address->ai_protocol);
    if (sock < 0)
    {
        *failure = errno;
        return -1;
    }
    
    // a server that hangs up must not end the app
    int on = 1;
    setsockopt(sock, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof(on));
    
    int flags = fcntl(sock, F_GETFL, 0);
    fcntl(sock, F_SETFL, flags | O_NONBLOCK);
    
    int result = 0;
    if (connect(sock, address->ai_addr, address->ai_addrlen) != 0)
    {
        result = errno;
        if (result == EINPROGRESS)
        {
            struct pollfd waiting = {sock, POLLOUT, 0};
            NSDate * end = [NSDate dateWithTimeIntervalSinceNow:timeLimit];
            int ready;
            do
            {
                ready = poll(&waiting, 1, (int)(MAX(end.timeIntervalSinceNow, 0) * 1000));
            }
            while ((ready < 0) && (errno == EINTR));
            
            socklen_t length = sizeof(result);
            if (ready == 0)
            {
                result = ETIMEDOUT;
            }
            else if ((ready < 0) || (getsockopt(sock, SOL_SOCKET, SO_ERROR, &result, &length) != 0))
            {
                result = errno;
            }
        }
    }
    
    if (result != 0)
    {
        close(sock);
        *failure = result;
        return -1;
    }
    
    fcntl(sock, F_SETFL, flags);
    return sock;
}

// ================================================================

int MacSVGConnectToHost(NSString * host, NSString * port, NSError ** error)
{
    NSCharacterSet * whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    host = [host stringByTrimmingCharactersInSet:whitespace];
    port = [port stringByTrimmingCharactersInSet:whitespace];
    
    if (host.length == 0)
    {
        setError(error, EINVAL, @"Enter a host name or address.");
        return -1;
    }
    
    if (port.length == 0)
    {
        port = @"22";
    }
    
    NSCharacterSet * notDigits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet;
    if (([port rangeOfCharacterFromSet:notDigits].location != NSNotFound)
            || (port.integerValue < 1) || (port.integerValue > 65535))
    {
        setError(error, EINVAL, [NSString stringWithFormat:
                @"\u201c%@\u201d is not a port number. Use a number from 1 to 65535; the usual one is 22.", port]);
        return -1;
    }
    
    int lookupError = 0;
    struct addrinfo * addresses = copyAddresses(host, port, &lookupError);
    if (addresses == NULL)
    {
        NSString * message = (lookupError == EAI_NONAME)
                ? @"The host name \u201c%@\u201d was not found. Check the spelling."
                : @"The host name \u201c%@\u201d could not be looked up. Check your network connection.";
        setError(error, lookupError, [NSString stringWithFormat:message, host]);
        return -1;
    }
    
    int count = 0;
    for (struct addrinfo * address = addresses; address != NULL; address = address->ai_next)
    {
        count++;
    }
    
    // Every address gets a share of the time, so one that is silent does not use it all.
    int sock = -1;
    int failure = 0;
    NSDate * end = [NSDate dateWithTimeIntervalSinceNow:kConnectTimeLimit];
    for (struct addrinfo * address = addresses; (address != NULL) && (sock < 0); address = address->ai_next)
    {
        int addressFailure = 0;
        sock = connectToAddress(address, MAX(end.timeIntervalSinceNow, 0) / count, &addressFailure);
        count--;
        
        // a refusal says more than the other reasons
        if ((sock < 0) && (failure != ECONNREFUSED))
        {
            failure = addressFailure;
        }
    }
    freeaddrinfo(addresses);
    
    if (sock < 0)
    {
        NSString * message = nil;
        switch (failure)
        {
            case ECONNREFUSED:
                message = [NSString stringWithFormat:@"\u201c%@\u201d refused the connection on port %@. "
                        "Check the port number, and that SFTP or SSH is turned on there.", host, port];
                break;
            case ETIMEDOUT:
                message = [NSString stringWithFormat:@"\u201c%@\u201d did not answer on port %@. "
                        "Check the host name and the port number.", host, port];
                break;
            case EHOSTUNREACH:
            case ENETUNREACH:
            case EHOSTDOWN:
                message = [NSString stringWithFormat:@"\u201c%@\u201d could not be reached. Check your network connection. "
                        "For a computer on your own network, also check that macSVG is turned on in "
                        "System Settings > Privacy & Security > Local Network.", host];
                break;
            default:
                message = [NSString stringWithFormat:@"The connection to \u201c%@\u201d on port %@ failed: %s.",
                        host, port, strerror(failure)];
                break;
        }
        setError(error, failure, message);
    }
    
    return sock;
}

// ================================================================

int MacSVGStartSession(LIBSSH2_SESSION * session, int sock, NSString * host, NSString * port, NSError ** error)
{
    int wasBlocking = libssh2_session_get_blocking(session);
    libssh2_session_set_blocking(session, 0);
    
    NSDate * end = [NSDate dateWithTimeIntervalSinceNow:kSessionTimeLimit];
    int result;
    while ((result = libssh2_session_handshake(session, sock)) == LIBSSH2_ERROR_EAGAIN)
    {
        NSTimeInterval timeLeft = end.timeIntervalSinceNow;
        if (timeLeft <= 0)
        {
            result = LIBSSH2_ERROR_TIMEOUT;
            break;
        }
        
        int directions = libssh2_session_block_directions(session);
        struct pollfd waiting = {sock, 0, 0};
        waiting.events |= (directions & LIBSSH2_SESSION_BLOCK_OUTBOUND) ? POLLOUT : 0;
        waiting.events |= ((directions & LIBSSH2_SESSION_BLOCK_INBOUND) || (directions == 0)) ? POLLIN : 0;
        poll(&waiting, 1, (int)(MIN(timeLeft, 0.5) * 1000));
    }
    
    libssh2_session_set_blocking(session, wasBlocking);
    
    if (result == LIBSSH2_ERROR_TIMEOUT)
    {
        setError(error, result, @"The server accepted the connection but did not answer as an SSH server. "
                "Check the port number.");
    }
    else if (result != 0)
    {
        char * reason = NULL;
        libssh2_session_last_error(session, &reason, NULL, 0);
        setError(error, result, [NSString stringWithFormat:
                @"A secure connection could not be started. Check that the port number is for SFTP or SSH. (%s, %d)",
                (reason != NULL) ? reason : "no reason given", result]);
    }
    else
    {
        size_t length = 0;
        int type = 0;
        const char * key = libssh2_session_hostkey(session, &length, &type);
        NSData * keyData = (key != NULL) ? [NSData dataWithBytes:key length:length] : [NSData data];
        if ([MacSVGServerIdentity isTrustedHost:host port:(port ?: @"") key:keyData] == NO)
        {
            result = LIBSSH2_ERROR_KEY_EXCHANGE_FAILURE;
            setError(error, result, @"The connection was canceled, because the server is not trusted. "
                    "Your password was not sent.");
        }
    }
    
    return result;
}
