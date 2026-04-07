/**
 * @description       : 
 * @author            : VQM - Cloud Coachers
 * @group             : 
 * @last modified on  : 03-30-2026
 * @last modified by  : VQM - Cloud Coachers
**/
@isTest
public class ProdIntegrationControllerTST {
    
    @TestSetup
    static void setupTestData() {
        Id standardPbId = Test.getStandardPricebookId();
        List<Pricebook2> stdList = [SELECT Id, IsActive FROM Pricebook2 WHERE Id = :standardPbId LIMIT 1];
        Pricebook2 stdPb;
        if (stdList.isEmpty()) {
            stdPb = new Pricebook2(
                Id = standardPbId,
                Name = 'Standard Price Book',
                IsActive = true
            );
            upsert stdPb;
        } else {
            stdPb = stdList[0];
            if (!stdPb.IsActive) {
                stdPb.IsActive = true;
                update stdPb;
            }
        }
        Pricebook2 pb = new Pricebook2(
            Name = 'Test Custom Price Book',
            IsActive = true
        );
        insert pb;
    
        List<Product2> productsToInsert = new List<Product2>();
        
        Product2 p1 = new Product2(
            Name = 'Test Product 1',
            ProductCode = 'TEST001',
            Description = 'A test product for local filtering',
            ExternalId__c = '999',
            Category__c = 'electronics',
            Brand__c = 'TestBrand',
            Rating__c = 4.5,
            Discount__c = 5.0,
            Thumbnail__c = 'https://cdn.dummyjson.com/test/image1.webp',
            IsActive = true
        );
        productsToInsert.add(p1);
        
        Product2 p2 = new Product2(
            Name = 'Test Product 2',
            ProductCode = 'TEST002',
            Description = 'Another test product',
            ExternalId__c = '998',
            Category__c = 'beauty',
            Brand__c = 'TestBrand2',
            Rating__c = 4.0,
            Discount__c = 10.0,
            Thumbnail__c = 'https://cdn.dummyjson.com/test/image2.webp',
            IsActive = true
        );
        productsToInsert.add(p2);
        
        insert productsToInsert;

        List<PricebookEntry> stdPbes = new List<PricebookEntry>();
        for (Product2 prod : productsToInsert) {
            stdPbes.add(new PricebookEntry(
                Pricebook2Id = stdPb.Id,
                Product2Id = prod.Id,
                UnitPrice = 99.99,
                IsActive = true,
                UseStandardPrice = false
            ));
        }
        insert stdPbes;


        List<PricebookEntry> pricebookEntries = new List<PricebookEntry>();
        
        for (Product2 prod : productsToInsert) {
            PricebookEntry pbe = new PricebookEntry(
                Pricebook2Id = pb.Id,
                Product2Id = prod.Id,
                UnitPrice = 99.99,
                IsActive = true
            );
            pricebookEntries.add(pbe);
        }
        
        insert pricebookEntries;
    }


    @isTest
    static void testSyncProductsFromAPI_Success() {
        Test.setMock(HttpCalloutMock.class, new DummyJSONWrapperTST());
        
        Map<String, Object> filters = new Map<String, Object> {
            'category' => 'beauty',
            'skip' => 0,
            'limit' => 30
        };

        Test.startTest();
        Map<String, Object> result = ProdIntegrationController.syncProductsFromAPI(filters);
        Test.stopTest();

        System.assertEquals(true, result.get('success'), 'La sincronización debe ser exitosa');
        System.assert(result.get('productsCreated') != null, 'Debe indicar productos creados');
        System.assert(result.get('productsUpdated') != null, 'Debe indicar productos actualizados');
        System.assert(result.get('productsFailed') != null, 'Debe indicar productos fallidos');
        System.assert(result.get('pricebookEntriesCreated') != null, 'Debe indicar PricebookEntries creadas');
        System.assertEquals(2, result.get('total'), 'El total debe ser 2');
    }

    @isTest
    static void testSyncProductsFromAPI_HttpError() {

        Test.setMock(HttpCalloutMock.class, new DummyJSONWrapperTST(400, 'error'));
        
        Map<String, Object> filters = new Map<String, Object> {
            'category' => 'beauty',
            'skip' => 0,
            'limit' => 30
        };


        Test.startTest();
        Map<String, Object> result = ProdIntegrationController.syncProductsFromAPI(filters);
        Test.stopTest();


        System.assertEquals(false, result.get('success'), 'La sincronización debe fallar');
        System.assert(result.get('error') != null, 'Debe retornar un mensaje de error');
        System.assert(((String)result.get('error')).contains('API'), 'El error debe mencionar el API');
    }


    @isTest
    static void testGetProducts_FilterByCategory() {

        Test.startTest();
        List<Map<String, Object>> products = ProdIntegrationController.getProducts(
            'electronics',  // category
            '',             // brand
            ''              // searchTerm
        );
        Test.stopTest();

        System.assertEquals(1, products.size(), 'Debe devolver 1 producto de la categoría electronics');
        System.assertEquals('Test Product 1', products[0].get('name'), 'El nombre debe coincidir');
        System.assertEquals('electronics', products[0].get('category'), 'La categoría debe ser electronics');
    }


    @isTest
    static void testGetProducts_FilterByBrand() {
        Test.startTest();
        List<Map<String, Object>> products = ProdIntegrationController.getProducts(
            '',             // category
            'TestBrand',    // brand
            ''              // searchTerm
        );
        Test.stopTest();


        System.assertEquals(1, products.size(), 'Debe devolver 1 producto de TestBrand');
        System.assertEquals('TestBrand', products[0].get('brand'), 'La marca debe ser TestBrand');
    }


    @isTest
    static void testGetProducts_FilterBySearchTerm() {
        Test.startTest();
        List<Map<String, Object>> products = ProdIntegrationController.getProducts(
            '',             // category
            '',             // brand
            '%test%'        // searchTerm
        );
        Test.stopTest();

        System.assertEquals(2, products.size(), 'Debe devolver 2 productos con "test" en el nombre');
    }


    @isTest
    static void testGetProducts_NoFilters() {
        
        Test.startTest();
        List<Map<String, Object>> products = ProdIntegrationController.getProducts('', '', '');
        Test.stopTest();

        System.assertEquals(2, products.size(), 'Debe devolver todos los productos');
        System.assert(products[0].get('price') != null, 'Debe incluir el precio del PricebookEntry');
    }

    @isTest
    static void testGetCategories() {
        
        Test.startTest();
        List<String> categories = ProdIntegrationController.getCategories();
        Test.stopTest();

        System.assertEquals(2, categories.size(), 'Debe devolver 2 categorías únicas');
        System.assert(categories.contains('electronics'), 'Debe contener electronics');
        System.assert(categories.contains('beauty'), 'Debe contener beauty');
    }

    @isTest
    static void testGetBrands() {
        
        Test.startTest();
        List<String> brands = ProdIntegrationController.getBrands();
        Test.stopTest();

        System.assertEquals(2, brands.size(), 'Debe devolver 2 marcas únicas');
        System.assert(brands.contains('TestBrand'), 'Debe contener TestBrand');
        System.assert(brands.contains('TestBrand2'), 'Debe contener TestBrand2');
    }


    @isTest
    static void testCalculateTotalStockValue() {
   
        List<Product2> products = [SELECT Id FROM Product2];
        List<String> productIds = new List<String>();
        for (Product2 p : products) {
            productIds.add(p.Id);
        }


        Test.startTest();
        Decimal totalValue = ProdIntegrationController.calculateTotalStockValue(productIds);
        Test.stopTest();

        System.assert(totalValue > 0, 'El valor total debe ser mayor a 0');
        System.assertEquals(199.98, totalValue, 'El valor total debe ser 199.98 (99.99 * 2)');
    }

    @isTest
    static void testCalculateTotalStockValue_EmptyList() {
        Test.startTest();
        Decimal totalValue = ProdIntegrationController.calculateTotalStockValue(new List<String>());
        Test.stopTest();

  
        System.assertEquals(0, totalValue, 'El valor total debe ser 0 para lista vacía');
    }

    @isTest
    static void testGetPricebooks() {

        Test.startTest();
        List<Map<String, String>> pricebooks = ProdIntegrationController.getPricebooks();
        Test.stopTest();

        System.assert(!pricebooks.isEmpty(), 'Debe haber al menos un pricebook');
        System.assert(pricebooks[0].get('id') != null, 'El pricebook debe tener ID');
        System.assert(pricebooks[0].get('name') != null, 'El pricebook debe tener nombre');
    }


    @isTest
    static void testSyncProductsFromAPI_BusinessRules() {

        Test.setMock(HttpCalloutMock.class, new DummyJSONWrapperTST());
        
        Map<String, Object> filters = new Map<String, Object> {
            'category' => 'beauty',
            'skip' => 0,
            'limit' => 30
        };


        Test.startTest();
        Map<String, Object> result = ProdIntegrationController.syncProductsFromAPI(filters);
        Test.stopTest();


        System.assertEquals(true, result.get('success'), 'Debe ser exitoso');
        System.assert((Integer)result.get('productsCreated') >= 0, 'Debe crear productos válidos');
    }


    @isTest
    static void testGetProducts_IncludeThumbnail() {

        Test.startTest();
        List<Map<String, Object>> products = ProdIntegrationController.getProducts('electronics', '', '');
        Test.stopTest();

        System.assertEquals(1, products.size(), 'Debe devolver 1 producto');
        System.assert(products[0].get('thumbnail') != null, 'Debe incluir el thumbnail');
        System.assertEquals('https://cdn.dummyjson.com/test/image1.webp', products[0].get('thumbnail'), 'El thumbnail debe coincidir');
    }

    @isTest
    static void testGetProducts_IncludeRating() {

        Test.startTest();
        List<Map<String, Object>> products = ProdIntegrationController.getProducts('electronics', '', '');
        Test.stopTest();

        System.assertEquals(1, products.size(), 'Debe devolver 1 producto');
        System.assert(products[0].get('rating') != null, 'Debe incluir el rating');
        System.assertEquals(4.5, products[0].get('rating'), 'El rating debe ser 4.5');
    }
}