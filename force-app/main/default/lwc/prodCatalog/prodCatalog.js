import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';

import syncProductsFromAPI from '@salesforce/apex/ProdIntegrationController.syncProductsFromAPI';
import getProducts from '@salesforce/apex/ProdIntegrationController.getProducts';
import getCategories from '@salesforce/apex/ProdIntegrationController.getCategories';
import getBrands from '@salesforce/apex/ProdIntegrationController.getBrands';
import getPricebooks from '@salesforce/apex/ProdIntegrationController.getPricebooks';

export default class ProdCatalog extends NavigationMixin(LightningElement) {
    @track products = [];
    @track categories = [];
    @track brands = [];
    @track pricebooks = [];
    searchTerm = '';
    selectedCategory = '';
    selectedBrand = '';
    selectedPricebook = '';
    isLoading = false;
    errorMessage = '';
    syncMessage = '';
    totalValue = 0;
    productCount = 0;
    
    debounceTimer;

    connectedCallback() {
        this.loadInitialData();
    }

    loadInitialData() {
        Promise.all([
            this.fetchCategories(),
            this.fetchBrands(),
            this.fetchPricebooks()
        ]).catch(error => {
            this.handleError('Failed to load initial data', error);
        });
    }

    fetchCategories() {
        return getCategories()
            .then(result => {
                this.categories = result || [];
                console.log('✓ Categories loaded:', this.categories.length);
            })
            .catch(error => {
                this.handleError('Failed to load categories', error);
            });
    }

    fetchBrands() {
        return getBrands()
            .then(result => {
                this.brands = result || [];
                console.log('✓ Brands loaded:', this.brands.length);
            })
            .catch(error => {
                this.handleError('Failed to load brands', error);
            });
    }

    fetchPricebooks() {
        return getPricebooks()
            .then(result => {
                this.pricebooks = result || [];
                if (this.pricebooks.length > 0) {
                    this.selectedPricebook = this.pricebooks[0].id;
                }
            })
            .catch(error => {
                this.handleError('Failed to load pricebooks', error);
            });
    }

    loadProducts() {
        this.isLoading = true;
        this.errorMessage = '';

        console.log('🔍 Loading products from Salesforce');
        console.log('Filters - Category:', this.selectedCategory, 'Brand:', this.selectedBrand, 'Search:', this.searchTerm);

        getProducts({
            category: this.selectedCategory,
            brand: this.selectedBrand,
            searchTerm: this.searchTerm ? '%' + this.searchTerm + '%' : ''
        })
            .then(result => {
                this.products = result || [];
                console.log('✓ Loaded', this.products.length, 'products');
                this.formatProducts();
                this.calculateTotalValue();
            })
            .catch(error => {
                this.handleError('Failed to load products', error);
                this.products = [];
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
        clearTimeout(this.debounceTimer);
        
        this.debounceTimer = setTimeout(() => {
            this.loadProducts();
        }, 500);
    }

    handleCategoryChange(event) {
        this.selectedCategory = event.target.value;
        this.loadProducts();
    }


    handleBrandChange(event) {
        this.selectedBrand = event.target.value;
        this.loadProducts();
    }

    handlePricebookChange(event) {
        this.selectedPricebook = event.target.value;
    }


    handleRefresh() {
        this.isLoading = true;
        this.errorMessage = '';
        this.syncMessage = '';

        console.log('🔄 Syncing from API to Salesforce');

        const filters = {
            searchTerm: this.searchTerm || '',
            category: this.selectedCategory || 'electronics',
            skip: 0,
            limit: 50
        };

        syncProductsFromAPI({ filters })
            .then(result => {
                if (result.success) {
                    this.syncMessage = `✅ Sync Complete!\n✓ Created: ${result.productsCreated}\n✓ Updated: ${result.productsUpdated}\n✗ Failed: ${result.productsFailed}\nPricebook Entries: ${result.pricebookEntriesCreated}`;
                    this.showToast('Success', 'Products synced to Salesforce!', 'success');
                    
                    setTimeout(() => {
                        this.loadProducts();
                    }, 1000);
                } else {
                    this.errorMessage = result.error;
                    this.showToast('Error', result.error, 'error');
                }
            })
            .catch(error => {
                this.handleError('Sync failed', error);
            })
            .finally(() => {
                this.isLoading = false;
            });
    }


    handleReload() {
        console.log('🧹 Clearing all filters');
        this.searchTerm = '';
        this.selectedCategory = '';
        this.selectedBrand = '';
        this.products = [];
        this.totalValue = 0;
        this.productCount = 0;
        this.errorMessage = '';
        this.syncMessage = '';
    }

    formatProducts() {
        this.products = this.products.map(prod => ({
            ...prod,
            discount: prod.discount ? parseFloat(prod.discount).toFixed(2) : 0,
            price: prod.price ? parseFloat(prod.price).toFixed(2) : 0,
            stock: prod.stock || 0,
            rating: prod.rating || 0
        }));
    }

    calculateTotalValue() {
        if (this.products.length === 0) {
            this.totalValue = 0;
            this.productCount = 0;
            return;
        }

        this.productCount = this.products.length;
        this.totalValue = this.products.reduce((sum, prod) => {
            return sum + (parseFloat(prod.price) || 0);
        }, 0).toFixed(2);
    }

    handleImageError(event) {
        event.target.src = 'https://via.placeholder.com/300x300?text=No+Image';
    }

    navigateToProduct(event) {
        const productId = event.target.dataset.productId;
        if (!productId || productId === 'undefined') {
            return;
        }

        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: productId,
                objectApiName: 'Product2',
                actionName: 'view'
            }
        });
    }

    handleError(title, error) {
        console.error(title, error);
        const errorMsg = error.body?.message || error.message || 'Unknown error occurred';
        this.errorMessage = `${title}: ${errorMsg}`;
        this.showToast('Error', this.errorMessage, 'error');
    }

    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }
}