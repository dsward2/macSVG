//
//  SFTPReadDir.h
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

// The folder could not be opened. The connection and the login were good.
extern const NSInteger MacSVGFolderErrorCode;

@interface SFTPReadDir : NSObject

// One dictionary for each file, with the keys flags, owner, group, size, dateTime and name. Needs no commands, because some
// servers allow only SFTP.
- (NSArray<NSDictionary *> *)execSFTPReadDir:(NSString *)hostaddrString port:(NSString *)portString user:(NSString *)usernameString
        password:(NSString *)passwordString sftppath:(NSString *)sftppathString sftpError:(NSError **)sftpError;

@end
