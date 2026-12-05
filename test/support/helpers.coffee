mongoose = require 'mongoose'
express = require 'express'
url = require 'url'
namespacedRequest = require 'namespaced-request'
Boom = require 'boom'
bodyParser = require 'body-parser'
{promisify} = require 'util'
cookieParser = require 'cookie-parser'

port = process.env.PORT || 65535

suiteHelpers =
  withModel: (args...) ->
    if typeof args[0] is 'string'
      name = args[0]
      schemaFn = args[1]
    else
      name = 'Model'
      schemaFn = args[0]

    beforeEach ->
      @mongooseConnection ?= mongoose.createConnection 'mongodb://127.0.0.1/test'
      schema = schemaFn.call @, mongoose
      model = @mongooseConnection.model name, schema
      @models ?= {}
      @models[name] = model
      @model ?= model
      model.deleteMany() # kill all lingering instances of model

    afterEach ->
      return unless @mongooseConnection
      @mongooseConnection.deleteModel /.+/

  withServer: (appFn) ->
    beforeEach (done) ->
      app = express()
      app.use bodyParser.json()
      app.use bodyParser.urlencoded(extended: true)
      app.use cookieParser()
      appFn.call @, app
      app.use (err, req, res, next) -> # add standard error-catching middleware
        throw err unless err.isBoom
        console.error err.output.payload
        res.status err.output.statusCode
        res.send err.output.payload
      @server = app.listen port, done
      request = namespacedRequest "http://127.0.0.1:#{port}"
      @request = {}
      for method in ['get', 'post', 'put', 'del']
        @request[method] = promisify request[method].bind(request)

    afterEach (done) ->
      return process.nextTick done unless @server
      @server.close done

module.exports.suite = (name, callback) ->
  describe name, ->
    callback suiteHelpers

module.exports.given = (name, callback) ->
  describe "given #{name}", callback
