mongoose = require 'mongoose'
expect = require('chai').expect
{suite, given} = require '../../support/helpers'
ResourceSchema = require '../../..'

suite 'DELETE one', ({withModel, withServer}) ->
  withModel (mongoose) ->
    mongoose.Schema name: String

  beforeEach ->
    schema = { '_id', 'name' }
    @resource = new ResourceSchema @model, schema
    @fruit = await @model.create name: 'banana'

  withServer (app) ->
    app.delete '/fruits/:_id', @resource.delete('_id'), @resource.send
    app

  it 'returns the saved resources', ->
    @response = await @request.del
      url: "/fruits/#{@fruit._id}"
      json: true
    expect(@response.statusCode).to.equal 204
    expect(await @model.countDocuments()).to.equal 0
