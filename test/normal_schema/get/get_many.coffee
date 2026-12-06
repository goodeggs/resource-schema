_ = require 'underscore'
mongoose = require 'mongoose'
expect = require('chai').expect
{suite, given} = require '../../support/helpers'
ResourceSchema = require '../../..'

suite 'GET many', ({withModel, withServer}) ->
  describe 'basic schema', ->
    withModel (mongoose) ->
      mongoose.Schema name: String

    beforeEach ->
      @resource = new ResourceSchema @model

    withServer (app) ->
      app.get '/res/', @resource.get(), @resource.send
      app

    it 'returns all of the objects', ->
      await @model.create name: "model_#{i}" for i in [0...10]
      response = await @request.get '/res/'
      expect(response.body.length).to.equal 10
      expect(response.body[0].name).to.equal 'model_0'

    it 'filters by a param', ->
      await @model.create name: 'one' for [0...10]
      await @model.create name: 'two' for [0...10]
      response = await @request.get '/res?name=one'
      expect(response.body.length).to.equal 10
      expect(response.body[0].name).to.equal 'one'

    it 'returns 400 if the supplied param is invalid', ->
      response = await @request.get '/res?_id=badId'
      expect(response.statusCode).to.equal 400
      expect(response.body).to.deep.equal
        statusCode: 400
        error: 'Bad Request'
        message: "'badId' is an invalid ObjectId for field '_id'"

  describe 'schema properties', ->
    describe 'get', ->
      withModel (mongoose) ->
        mongoose.Schema
          firstName: String
          lastName: String

      beforeEach ->
        await @model.create
          firstName: 'eric'
          lastName: 'cartman'

        await @model.create
          firstName: 'kyle'
          lastName: 'broflovski'

        schema =
          'firstName': 'firstName'
          'lastName': 'lastName'
          'fullName':
            get: (employee) ->
              employee.firstName + ' ' + employee.lastName

        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/employees', @resource.get(), @resource.send

      it 'returns all fields in the model', ->
        response = await @request.get
          url: '/employees',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2
        expect(response.body[0].fullName).to.equal 'eric cartman'
        expect(response.body[1].fullName).to.equal 'kyle broflovski'

    describe 'find', ->
      withModel (mongoose) ->
        mongoose.Schema
          price: Number

      beforeEach ->
        await @model.create price: 10
        await @model.create price: 20
        await @model.create price: 27
        schema =
          'price': 'price'
          'minPrice':
            find: (value) ->
              'price': {$gt: value}

        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/products', @resource.get(), @resource.send

      it 'queries with the finder', ->
        response = await @request.get
          url: '/products?minPrice=15',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2
        expect(response.body[0].price).to.equal 20
        expect(response.body[1].price).to.equal 27

    describe 'filter', ->
      withModel (mongoose) ->
        mongoose.Schema
          price: Number

      beforeEach ->
        await @model.create price: 20
        await @model.create price: 27
        await @model.create price: 10

        schema =
          'price': 'price'
          'minPrice':
            filter: (value, documents) ->
              documents.filter (document) ->
                document?.price > value

        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/products', @resource.get(), @resource.send

      it 'filters by the correct values', ->
        response = await @request.get
          url: '/products?minPrice=12',
          json: true

        expect(response.body.length).to.equal 2
        priceValues = _(response.body).pluck('price')
        expect(priceValues).to.include 20
        expect(priceValues).to.include 27

    describe 'optional', ->
      withModel (mongoose) ->
        mongoose.Schema
          name: String
          calories: Number

      beforeEach ->
        schema =
          'name': 'name'
          'calories':
            optional: true
            field: 'calories'
          'isDelicious':
            optional: true
            get: -> true
        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/foods', @resource.get(), @resource.send
        app

      beforeEach ->
        targetId = new mongoose.Types.ObjectId()
        await @model.create
          name: 'chocolate'
          calories: 5000
        await @model.create
          name: 'truffle'
          calories: 3000

      it 'excludes optional fields when no $add query parameter', ->
        response = await @request.get
          url: '/foods',
          json: true
        expect(response.body.length).to.equal 2
        expect(response.body[0].calories).to.be.undefined
        expect(response.body[0].isDelicious).to.be.undefined
        expect(response.body[1].calories).to.be.undefined
        expect(response.body[1].isDelicious).to.be.undefined

      it 'adds optional field with add query parameter', ->
        response = await @request.get
          url: '/foods?$add=calories',
          json: true
        expect(response.body.length).to.equal 2
        expect(response.body[0].calories).to.equal 5000
        expect(response.body[1].calories).to.equal 3000

      it 'adds optional get: field with $add query parameter', ->
        response = await @request.get
          url: '/foods?$add=isDelicious',
          json: true
        expect(response.body.length).to.equal 2
        expect(response.body[0].isDelicious).to.equal true
        expect(response.body[1].isDelicious).to.equal true

    describe 'validate', ->
      describe 'invalid query paramter', ->
        withModel (mongoose) ->
          mongoose.Schema day: String

        beforeEach ->
          @resource = new ResourceSchema @model, {'day'}, queryParams:
            after:
              type: String
              validate: (value) ->
                /\d{4}-\d{2}-\d{2}/.test(value)
              find: (value) ->
                day: $gte: value

        withServer (app) ->
          app.get '/res/', @resource.get(), @resource.send
          app

        it 'returns a 400 if the query parameter is invalid', ->
          response = await @request.get '/res/?after=20141006'
          expect(response.statusCode).to.equal 400

      describe 'invalid array query parameter', ->
        withModel (mongoose) ->
          mongoose.Schema day: String

        beforeEach ->
          weekdayMap =
            Mo: '2014-12-01'
            Tu: '2014-12-02'
            We: '2014-12-03'
            Th: '2014-12-04'
            Fr: '2014-12-05'
          @resource = new ResourceSchema @model, {'day'}, queryParams:
            weekdays:
              type: String
              isArray: true
              validate: (weekday) ->
                weekday in Object.keys weekdayMap
              find: (weekdays) ->
                day: $in: (weekdayMap[weekday] for weekday in weekdays)

        withServer (app) ->
          app.get '/res/', @resource.get(), @resource.send
          app

        it 'returns a 400 if the query parameter is invalid', ->
          response = await @request.get '/res/?weekdays=Mo&weekdays=Su'
          expect(response.statusCode).to.equal 400

  describe 'query parameters', ->
    describe '$limit', ->
      withModel (mongoose) ->
        mongoose.Schema { name: String }

      beforeEach ->
        await @model.create { name: 'Bilbo' }
        await @model.create { name: 'Frodo' }
        await @model.create { name: 'Mary' }
        await @model.create { name: 'Pippin' }

        schema = { 'name' }
        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/characters', @resource.get(), @resource.send

      it 'limits the returned results', ->
        response = await @request.get
          url: '/characters?$limit=2',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2

    describe '$addResourceCount', ->
      withModel (mongoose) ->
        mongoose.Schema { name: String, isHobbit: Boolean }

      beforeEach ->
        await @model.create { name: 'Bilbo', isHobbit: true }
        await @model.create { name: 'Frodo', isHobbit: true  }
        await @model.create { name: 'Mary', isHobbit: true  }
        await @model.create { name: 'Pippin', isHobbit: true  }
        await @model.create { name: 'Gandalf', isHobbit: false  }

        schema = { 'name', 'isHobbit' }
        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/characters', @resource.get(), @resource.send

      it 'calculates what the total resource count would be if the query were not limited', ->
        response = await @request.get
          url: '/characters?$limit=1&isHobbit=true&$addResourceCount=true',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 1
        expect(response.headers['x-resource-count']).to.equal '4'

      it 'doesnt add resource count if $addResourceCount not included', ->
        response = await @request.get
          url: '/characters?$limit=2',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2
        expect(response.headers['x-resource-count']).to.be.undefined

    describe '$skip', ->
      withModel (mongoose) ->
        mongoose.Schema { name: String }

      beforeEach ->
        await @model.create { name: 'Bilbo' }
        await @model.create { name: 'Frodo' }
        await @model.create { name: 'Mary' }
        await @model.create { name: 'Pippin' }

        schema = { 'name' }
        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/characters', @resource.get(), @resource.send

      it 'skips results', ->
        response = await @request.get
          url: '/characters?$skip=1',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 3

    describe '$sort', ->
      withModel (mongoose) ->
        mongoose.Schema { name: String, age: Number }

      beforeEach ->
        await @model.create { name: 'Mary', age: 50 }
        await @model.create { name: 'Mary', age: 100 }
        await @model.create { name: 'Pippin', age: 50  }
        await @model.create { name: 'Bilbo', age: 50 }
        await @model.create { name: 'Frodo', age: 50 }

        schema = { 'name', 'age' }
        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/characters', @resource.get(), @resource.send

      it 'sorts results ascending', ->
        response = await @request.get
          url: '/characters?$sort=name',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 5
        expect(response.body[0]).to.have.property 'name', 'Bilbo'
        expect(response.body[1]).to.have.property 'name', 'Frodo'
        expect(response.body[2]).to.have.property 'name', 'Mary'
        expect(response.body[3]).to.have.property 'name', 'Mary'
        expect(response.body[4]).to.have.property 'name', 'Pippin'

      it 'sorts results descending', ->
        response = await @request.get
          url: '/characters?$sort=-name',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 5
        expect(response.body[4]).to.have.property 'name', 'Bilbo'
        expect(response.body[3]).to.have.property 'name', 'Frodo'
        expect(response.body[2]).to.have.property 'name', 'Mary'
        expect(response.body[1]).to.have.property 'name', 'Mary'
        expect(response.body[0]).to.have.property 'name', 'Pippin'

      it 'sorts by multiple values', ->
        response = await @request.get
          url: '/characters?$sort=name&$sort=age',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 5

        expect(response.body[0]).to.have.property 'name', 'Bilbo'
        expect(response.body[1]).to.have.property 'name', 'Frodo'

        expect(response.body[2]).to.have.property 'name', 'Mary'
        expect(response.body[2]).to.have.property 'age', 50

        expect(response.body[3]).to.have.property 'name', 'Mary'
        expect(response.body[3]).to.have.property 'age', 100

        expect(response.body[4]).to.have.property 'name', 'Pippin'

    describe '$select', ->
      describe 'normal field', ->
        withModel (mongoose) ->
          mongoose.Schema { name: String, weapon: String }

        beforeEach ->
          await @model.create { name: 'Frodo', weapon: 'dagger' }
          await @model.create { name: 'Aaragorn', weapon: 'sword' }

          schema = { 'name', 'weapon' }
          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/characters', @resource.get(), @resource.send

        it 'selects from the available resource fields', ->
          response = await @request.get
            url: '/characters?$select=name',
            json: true
          expect(response.body.length).to.equal 2
          expect(response.body[0].name).to.equal 'Frodo'
          expect(response.body[0].weapon).to.be.undefined

      describe 'nested field', ->
        withModel (mongoose) ->
          mongoose.Schema info: { name: String, weapon: String }

        beforeEach ->
          await @model.create info: { name: 'Frodo', weapon: 'dagger' }
          await @model.create info: { name: 'Aaragorn', weapon: 'sword' }

          schema = { 'info.name', 'info.weapon' }
          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/characters', @resource.get(), @resource.send

        it 'selects from the available resource fields', ->
          response = await @request.get
            url: '/characters?$select=info.name',
            json: true
          expect(response.body.length).to.equal 2
          expect(response.body[0].info.name).to.equal 'Frodo'
          expect(response.body[0].info.weapon).to.be.undefined

      describe 'multiple fields', ->
        withModel (mongoose) ->
          mongoose.Schema { name: String, weapon: String, age: Number }

        beforeEach ->
          await @model.create { name: 'Frodo', weapon: 'dagger', age: 50 }
          await @model.create { name: 'Aaragorn', weapon: 'sword', age: 87 }

          schema = { 'name', 'weapon', 'age' }
          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/characters', @resource.get(), @resource.send

        it 'selects from the available resource fields', ->
          response = await @request.get
            url: '/characters?$select=name&$select=age',
            json: true
          expect(response.body.length).to.equal 2
          expect(response.body[0].name).to.equal 'Frodo'
          expect(response.body[0].weapon).to.be.undefined
          expect(response.body[0].age).to.equal 50

        it 'selects from the available resource fields (space syntax)', ->
          response = await @request.get
            url: '/characters?$select=name age',
            json: true
          expect(response.body.length).to.equal 2
          expect(response.body[0].name).to.equal 'Frodo'
          expect(response.body[0].weapon).to.be.undefined
          expect(response.body[0].age).to.equal 50

    describe 'querying by schema fields', ->
      describe 'normal field', ->
        withModel (mongoose) ->
          mongoose.Schema name: String

        beforeEach ->
          @resource = new ResourceSchema @model

        withServer (app) ->
          app.get '/numbers', @resource.get(), @resource.send
          app

        it 'filters by a param', ->
          await @model.create name: 'one' for [0...10]
          await @model.create name: 'two' for [0...10]
          response = await @request.get '/numbers?name=one'
          expect(response.body.length).to.equal 10
          expect(response.body[0].name).to.equal 'one'

        it 'returns 400 if the supplied param is invalid', ->
          response = await @request.get '/numbers?_id=badId'
          expect(response.statusCode).to.equal 400
          expect(response.body).to.deep.equal
            statusCode: 400
            error: 'Bad Request'
            message: "'badId' is an invalid ObjectId for field '_id'"

      describe 'nested field', ->
        withModel (mongoose) ->
          mongoose.Schema
            product:
              price: Number

        beforeEach ->
          await @model.create product: price: 20
          await @model.create product: price: 27
          schema = {'product.price'}
          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        beforeEach ->
          @response = await @request.get
            url: '/products?product[price]=27',
            json: true

        it 'queries by the field', ->
          expect(@response.body.length).to.equal 1
          expect(@response.body[0].product.price).to.equal 27

      describe 'querying by an array', ->
        withModel (mongoose) ->
          mongoose.Schema price: Number

        withServer (app) ->
          @resource = new ResourceSchema @model, {'price'}
          app.get '/products', @resource.get(), @resource.send

        beforeEach ->
          await @model.create price: 10
          await @model.create price: 12
          await @model.create price: 20
          await @model.create price: 27

        it 'returns all documents the match the values in the array', ->
          @response = await @request.get
            url: '/products?price=12&price=27',
            json: true

          expect(@response.statusCode).to.equal 200
          expect(@response.body).to.have.length 2
          expect(@response.body[0]).to.have.property 'price', 12
          expect(@response.body[1]).to.have.property 'price', 27

        it 'transforms object array to the array', ->
          @response = await @request.get
            url: '/products?price[0]=12&price[1]=27&price[2]=10',
            json: true

          expect(@response.statusCode).to.equal 200
          expect(@response.body).to.have.length 3
          prices = @response.body.map (product) -> product.price
          expect(prices).to.include 10, 12, 27

      describe 'renamed field', ->
        withModel (mongoose) ->
          mongoose.Schema
            product:
              price: Number

        beforeEach ->
          await @model.create product: price: 20
          await @model.create product: price: 27
          schema = {'productPrice': 'product.price'}
          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        it 'filters by the field, and returns the resource with the renamed field', ->
          response = await @request.get
            url: '/products?productPrice=27',
            json: true
          expect(response.body.length).to.equal 1
          expect(response.body[0].productPrice).to.equal 27

  describe 'options', ->
    describe 'find', ->
      withModel (mongoose) ->
        mongoose.Schema
          price: Number
          active: Boolean

      withServer (app) ->
        schema = { 'price' }
        options = {
          find: -> { active: true }
        }
        @resource = new ResourceSchema @model, schema, options
        app.get '/products', @resource.get(), @resource.send

      beforeEach ->
        await @model.create
          price: 10
          active: true
        await @model.create
          price: 20
          active: true
        await @model.create
          price: 27
          active: false

      it 'runs the finder for every request', ->
        response = await @request.get
          url: '/products',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2
        expect(response.body[0].price).to.equal 10
        expect(response.body[1].price).to.equal 20

    describe 'filter', ->
      withModel (mongoose) ->
        mongoose.Schema name: String

      withServer (app) ->
        @resource = new ResourceSchema @model, {'name'},
          filter: (documents) ->
            documents.filter ({name}) ->
              name isnt 'bad'
        app.get '/res', @resource.get(), @resource.send

      beforeEach ->
        await @model.create name: 'hello'
        await @model.create name: 'bad'
        await @model.create name: 'goodbye'

      it 'applies the filter to every request', ->
        response = await @request.get '/res'
        expect(response.body).to.deep.equal [
          {name: 'hello'}
          {name: 'goodbye'}
        ]

    describe 'resolve', ->
      withModel (mongoose) ->
        mongoose.Schema { name: String }

      beforeEach ->
        user1 = await @model.create { name: 'Bilbo' }
        user2 = await @model.create { name: 'Frodo' }

        schema = {
          'name': 'name'
          'orderCount':
            get: (user, {orderCountByUserId}) ->
              orderCountByUserId[user._id]
        }

        @resource = new ResourceSchema @model, schema,
          resolve:
            orderCountByUserId: ({}, done) ->
              result = {}
              result[user1._id] = 5
              result[user2._id] = 10
              done(null, result)

      withServer (app) ->
        app.get '/users', @resource.get(), @resource.send

      it 'exposes the resolved variable to getters and setters', ->
        response = await @request.get
          url: '/users',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2
        expect(_(response.body).findWhere({name: 'Bilbo'})).to.have.property 'orderCount', 5
        expect(_(response.body).findWhere({name: 'Frodo'})).to.have.property 'orderCount', 10

    describe 'limit', ->
      describe 'positive number', ->
        withModel (mongoose) ->
          mongoose.Schema { name: String }

        withServer (app) ->
          @resource = new ResourceSchema @model, { 'name' }, { limit: 2 }
          app.get '/users', @resource.get(), @resource.send

        beforeEach ->
          await @model.create { name: 'Bilbo' }
          await @model.create { name: 'Frodo' }
          await @model.create { name: 'Mary' }
          await @model.create { name: 'Pippin' }

        it 'limits the returned documents', ->
          response = await @request.get
            url: '/users',
            json: true

          expect(response.statusCode).to.equal 200
          expect(response.body.length).to.equal 2

      describe 'unlimited', ->
        withModel (mongoose) ->
          mongoose.Schema
            name: String

        withServer (app) ->
          @resource = new ResourceSchema @model, {'_id', 'name'}, {limit: 0}
          app.get '/res/', @resource.get(), @resource.send

        it 'returns all results with limit 0', ->
          await @model.create name: "model_#{i}" for i in [0...1050]
          response = await @request.get '/res/'
          expect(response.body.length).to.equal 1050

    describe 'queryParams', ->
      withModel (mongoose) ->
        mongoose.Schema { name: String }

      beforeEach ->
        await @model.create { name: 'Aragorn' }
        await @model.create { name: 'Bilbo' }
        await @model.create { name: 'Gimli' }
        await @model.create { name: 'Frodo' }

        schema = { 'name' }

        queryParams =
          isHobbit:
            find: (value) ->
              name: $in: ['Bilbo', 'Frodo', 'Sam', 'Merry', 'Pippin']

        @resource = new ResourceSchema @model, schema, {queryParams}

      withServer (app) ->
        app.get '/characters', @resource.get(), @resource.send

      it 'searches by the parameter', ->
        response = await @request.get
          url: '/characters?isHobbit=true',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 2
        nameValues = _(response.body).pluck('name')
        expect(nameValues).to.include 'Bilbo'
        expect(nameValues).to.include 'Frodo'

  describe 'using reserved keywords in schema', ->
    describe 'type', ->
      withModel (mongoose) ->
        mongoose.Schema
          type: String

      withServer (app) ->
        @resource = new ResourceSchema @model, {'_id', 'type'}
        app.get '/products', @resource.get(), @resource.send

      it 'includes in schema if not a function', ->
        _id = new mongoose.Types.ObjectId()
        await @model.create {type: 'fruit'}
        response = await @request.get "/products"
        expect(response.body).to.have.length 1
        expect(response.body[0]).to.have.property '_id'
        expect(response.body[0]).to.have.property 'type', 'fruit'

    describe 'optional', ->
      withModel (mongoose) ->
        mongoose.Schema
          optional: Boolean

      withServer (app) ->
        @resource = new ResourceSchema @model, {'_id', 'optional'}
        app.get '/products', @resource.get(), @resource.send

      it 'includes in schema if not a boolean', ->
        _id = new mongoose.Types.ObjectId()
        await @model.create {optional: true}
        response = await @request.get "/products"
        expect(response.body).to.have.length 1
        expect(response.body[0]).to.have.property '_id'
        expect(response.body[0]).to.have.property 'optional', true

  describe 'edge cases', ->
    describe 'default on mongoose model', ->
      withModel (mongoose) ->
        mongoose.Schema
          name: {type: String, default: 'foo'}

      withServer (app) ->
        @resource = new ResourceSchema @model, {'_id', 'name'}, {fat: true}
        app.get '/bar', @resource.get(), @resource.send

      it 'uses the mongoose schema defaults with the fat model option', ->
        _id = new mongoose.Types.ObjectId()
        await @model.collection.insertOne {_id}
        response = await @request.get "/bar"
        expect(response.body).to.have.length 1
        expect(response.body[0]).to.have.property '_id'
        expect(response.body[0]).to.have.property 'name', 'foo'

    describe 'default limit of 1000', ->
      withModel (mongoose) ->
        mongoose.Schema
          name: String

      withServer (app) ->
        @resource = new ResourceSchema @model, {'_id', 'name'}
        app.get '/res/', @resource.get(), @resource.send

      it 'sets a default limit of 1000', ->
        await @model.create name: "model_#{i}" for i in [0...1050]
        response = await @request.get '/res/'
        expect(response.body.length).to.equal 1000

    describe 'document with nested field', ->
      withModel (mongoose) ->
        mongoose.Schema
          firstName: String
          lastName: String

      beforeEach ->
        await @model.create
          firstName: 'eric'
          lastName: 'cartman'

        schema =
          'name':
            'first': 'firstName'
            'last': 'lastName'
            'full':
              get: (employee) ->
                employee.firstName + ' ' + employee.lastName

        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/employees', @resource.get(), @resource.send

      it 'returns the nested field as a normal object (not a dot string)', ->
        response = await @request.get
          url: '/employees',
          json: true

        expect(response.statusCode).to.equal 200
        expect(response.body.length).to.equal 1
        expect(response.body[0].name.full).to.equal 'eric cartman'

    describe 'getting document with falsy value', ->
      withModel (mongoose) ->
        mongoose.Schema
          name: String

      beforeEach ->
        await @model.create name: ''
        schema = {'name'}
        @resource = new ResourceSchema @model, schema

      withServer (app) ->
        app.get '/fruits', @resource.get(), @resource.send

      it 'filters by the param', ->
        response = await @request.get
          url: '/fruits',
          json: true

        expect(response.body.length).to.equal 1
        expect(response.body[0].name).to.equal ''

    describe 'find functions returning objects with duplicate keys', ->
      given 'object values', ->
        withModel (mongoose) ->
          mongoose.Schema
            price: Number

        beforeEach ->
          await @model.create price: 10
          await @model.create price: 20
          await @model.create price: 27
          schema =
            price: 'price'
            minPrice:
              find: (value) ->
                'price': {$gt: value}
            maxPrice:
              find: (value) ->
                'price': {$lt: value}

          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        it 'merges queries logically', ->
          response = await @request.get
            url: '/products?minPrice=15&maxPrice=22',
            json: true

          expect(response.statusCode).to.equal 200
          expect(response.body.length).to.equal 1
          expect(response.body[0].price).to.equal 20

      given 'array values', ->
        withModel (mongoose) ->
          mongoose.Schema
            costsMoney: Boolean
            price: Number

        beforeEach ->
          await @model.create costsMoney: false, price: 97
          await @model.create costsMoney: true, price: 0
          await @model.create costsMoney: true, price: 1
          await @model.create costsMoney: true, price: 6
          await @model.create costsMoney: true, price: 10
          await @model.create costsMoney: true, price: 15
          await @model.create costsMoney: false, price: 25
          schema =
            'price': 'price'
            'costsMoney': 'costsMoney'
            'isFree':
              find: ->
                $or: [
                  {costsMoney: false}
                  {price: 0}
                ]
            'isMultipleOfThreeOrFive':
              find: ->
                $or: [
                  {$where: "this.price % 3 == 0"}
                  {$where: "this.price % 5 == 0"}
                ]

          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        it 'merges queries logically', ->
          response = await @request.get
            url: '/products?isFree=true&isMultipleOfThreeOrFive=true',
            json: true

          # isFree should return 97, 0, 25
          # isMultipleOfThreeOrFive should return 0, 6, 10, 15, 25
          # intersection of both is 0, 25
          expect(response.statusCode).to.equal 200
          expect(response.body.length).to.equal 2
          expect(response.body[0]).to.have.property 'price', 0
          expect(response.body[1]).to.have.property 'price', 25

      given '$and operators', ->
        withModel (mongoose) ->
          mongoose.Schema
            price: Number
            fee: Number
            sweetDeal: Boolean

        beforeEach ->
          await @model.create price: 10, fee: 0, sweetDeal: false
          await @model.create price: 10, fee: 2, sweetDeal: false
          await @model.create price: 0, fee: 2, sweetDeal: true
          await @model.create price: 0, fee: 0, sweetDeal: false
          await @model.create price: 0, fee: 0, sweetDeal: true
          schema =
            'price': 'price'
            'fee': 'fee'
            'sweetDeal': 'sweetDeal'
            'isFree':
              find: ->
                $and: [
                  {price: 0}
                  {fee: 0}
                ]
            'isReasonablyPriced':
              find: ->
                $and: [
                  {price: $lte: 5}
                  {fee: $lte: 2}
                  {sweetDeal: true}
                ]

          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        it 'merges queries logically', ->
          response = await @request.get
            url: '/products?isFree=true&isReasonablyPriced=true',
            json: true

          # isFree would return 4th and 5th
          # isReasonablyPriced would return 3rd and 5th
          # intersection is [5th]
          expect(response.statusCode).to.equal 200
          expect(response.body.length).to.equal 1
          expect(response.body[0]).to.have.property 'price', 0
          expect(response.body[0]).to.have.property 'sweetDeal', true

      given 'primitive values', ->
        withModel (mongoose) ->
          mongoose.Schema
            price: Number

        beforeEach ->
          await @model.create price: 0
          await @model.create price: 1
          await @model.create price: 15
          schema =
            price: 'price'
            isFree:
              find: (isFree) ->
                'price': if isFree then 0 else $gt: 0
            isEligibleForSaleAtDollarStores:
              find: (isEligible) ->
                'price': if isEligible then 1 else $ne: 1

          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        it 'merges queries logically', ->
          response = await @request.get
            url: '/products?isFree=true&isEligibleForSaleAtDollarStores=true',
            json: true

          expect(response.statusCode).to.equal 200
          expect(response.body.length).to.equal 0
          # no documents have both price: 0 and price: 1

      given 'nested duplicate keys', ->
        withModel (mongoose) ->
          mongoose.Schema
            product:
              price: Number

        beforeEach ->
          await @model.create 'product.price': 0
          await @model.create 'product.price': 1
          await @model.create 'product.price': 15
          schema =
            'product.price': 'product.price'
            isFree:
              find: (isFree) ->
                # intentionally not using dot notation to cause conflict at root AND second level
                product: price: if isFree then 0 else $gt: 0
            isEligibleForSaleAtDollarStores:
              find: (isEligible) ->
                product: price: if isEligible then 1 else $ne: 1

          @resource = new ResourceSchema @model, schema

        withServer (app) ->
          app.get '/products', @resource.get(), @resource.send

        it 'merges queries logically', ->
          response = await @request.get
            url: '/products?isFree=true&isEligibleForSaleAtDollarStores=true',
            json: true

          expect(response.statusCode).to.equal 200
          expect(response.body.length).to.equal 0
          # no documents have both price: 0 and price: 1
