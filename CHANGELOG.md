# 3.0.0

## Breaking Changes
- Requires mongoose 5.2 or newer. Works with mongoose 5 through 8: model calls use promises instead of callbacks, `countDocuments` instead of `count` and `findOneAndDelete` instead of `findOneAndRemove`.

## Bugfixes
- Query params for ObjectId fields are converted again on mongoose versions that report the path instance as `ObjectId` rather than `ObjectID`.

# 1.2.0

## Bugfixes
- Finders returning duplicate query object keys with non-object values were getting clobbered in some cases

# 1.1.0
## Features
- $limit=0 and limit:0 can be used to return all matching results (unlimited)

# 1.0.0

## Breaking Changes
- GET calls now make a lean query. If you need access to mongoose defaults, virtuals, etc. use `{fat: true}` as an option when defining the Resource.

# 0.19.0

## Features
- add $skip query
- add $sort query
- add $addResourceCount query

# 0.15.0

## Features
- put requests trigger mongoose document middleware (save hooks, validation, etc.)

# 0.14.0

## Bugfixes
- POST of a non-array resource was not responding with the post-mongoose-save model

# 0.13.0

## Breaking changes
- remove support for aggregate schemas

## Bugfixes
- use mongoose defaults when generating resource

# 0.12.1

## Bug Fixes
- add mongoose as a dependency (not just a dev dependency)

# 0.12.0

## Features
- $in queries (e.g /products?name=apple&name=orange)

## Breaking Changes
- options.defaultQuery => options.find, and is now a function
- options.defaultLimit => options.limit
