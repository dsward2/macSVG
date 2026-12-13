//
//  MCPPrompts.m
//  macSVG
//

#import "MCPPrompts.h"

@implementation MCPPrompts

+ (NSArray *)promptDefinitions
{
    return @[
        @{@"name": @"animate-scene",
          @"title": @"Animate a scene",
          @"description": @"Draw a looping 480 x 360 SMIL animation in macSVG.",
          @"arguments": @[@{@"name": @"scene", @"description": @"What to show", @"required": @NO}]},
        @{@"name": @"draw-incrementally",
          @"title": @"Draw step by step",
          @"description": @"Draw something in small steps that you can watch.",
          @"arguments": @[@{@"name": @"subject", @"description": @"What to draw", @"required": @NO}]},
        @{@"name": @"explain-document",
          @"title": @"Explain this drawing",
          @"description": @"Explain what the frontmost document shows and how it is built.",
          @"arguments": @[]}];
}

+ (NSDictionary *)promptForParams:(NSDictionary *)params
{
    NSDictionary * arguments = [params[@"arguments"] isKindOfClass:[NSDictionary class]] ? params[@"arguments"] : @{};

    NSString * (^argument)(NSString *, NSString *) = ^NSString *(NSString * name, NSString * fallback) {
        NSString * value = [arguments[name] isKindOfClass:[NSString class]] ? arguments[name] : nil;
        return value.length ? value : fallback;
    };

    NSString * name = params[@"name"];
    NSString * text = nil;

    if ([name isEqual:@"animate-scene"])
    {
        text = [NSString stringWithFormat:@"Draw and animate this scene in the frontmost macSVG document: %@\n\n"
                @"- The canvas is 480 x 360. Make one with new_document if nothing suitable is open. If the document "
                @"already has a drawing, ask me first.\n"
                @"- Animate with SMIL elements only (animate, animateTransform, animateMotion, set). No scripts.\n"
                @"- Make it loop, with repeatCount=\"indefinite\".\n"
                @"- Add it in small steps, the background first, with one add_elements call per reply.\n"
                @"- Check a still frame or two with render_preview and its time option, and fix what looks wrong.\n"
                @"- Then play it with set_animation_state.",
                argument(@"scene", @"(ask me what to show)")];
    }
    else if ([name isEqual:@"draw-incrementally"])
    {
        text = [NSString stringWithFormat:@"Draw this in the frontmost macSVG document: %@\n\n"
                @"Work in small steps, from the background to the details, with one add_elements call for each part "
                @"and a group with an id for each. Add a simple background straight away, then make one call per reply "
                @"and wait for its result, so that I can see each part appear. After each step, look at render_preview, fix problems, and tell "
                @"me in a few words what you added.",
                argument(@"subject", @"(ask me what to draw)")];
    }
    else if ([name isEqual:@"explain-document"])
    {
        text = @"Explain the frontmost macSVG document. Use list_documents, get_outline and render_preview. Say what "
                @"the drawing shows, how it is put together (groups, definitions, animations) and anything that looks "
                @"wrong or unused. Do not change anything.";
    }
    else
    {
        return nil;
    }

    return @{@"messages": @[@{@"role": @"user", @"content": @{@"type": @"text", @"text": text}}]};
}

@end
