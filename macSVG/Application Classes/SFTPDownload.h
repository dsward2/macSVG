//
//  SFTPDownload.h
//  macSVG
//
//  Created by Douglas Ward on 10/1/13.
//
//

// adapted from -
//
//  DFSSHWrapper
//
//  Created by Daniel Finneran on 23/10/2011.
//  Copyright 2011 Home. All rights reserved.
//
// and libssh2 - http://libssh2.org

#import <Foundation/Foundation.h>

@interface SFTPDownload : NSObject

- (NSData *)execSFTPDownloadHostaddr:(NSString *)hostaddrString port:(NSString *)portString user:(NSString *)usernameString
        password:(NSString *)passwordString sftppath:(NSString *)sftppathString
        sftpError:(NSError **)sftpError;

@end
