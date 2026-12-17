import React from 'react';
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import App, { CustomerPage, DealerPage, NotificationProvider } from './App.jsx';

jest.mock('./api.js', () => ({ api: jest.fn() }));
import { api } from './api.js';

beforeEach(() => {
  localStorage.clear();
  sessionStorage.clear();
  jest.clearAllMocks();
});

describe('AutoHub UI', () => {
  it('restores the selected page after a reload', () => {
    api.mockImplementation(() => new Promise(() => {}));
    const { unmount } = render(<App />);
    fireEvent.click(screen.getByRole('button', { name: 'About' }));
    expect(sessionStorage.getItem('autohub_page')).toBe('about');

    unmount();
    render(<App />);
    expect(screen.getByRole('button', { name: 'About' })).toHaveClass('active');
  });

  it.each([
    ['visitor', null, 'about', 'About'],
    ['customer', { role: 'CUSTOMER' }, 'customer', 'My activity'],
    ['dealer', { role: 'DEALER' }, 'dealer', 'Dealer dashboard'],
    ['admin', { role: 'ADMIN' }, 'admin', 'Admin dashboard']
  ])('restores an authorized page for a %s', (_, user, page, label) => {
    if (user) localStorage.setItem('autohub_user', JSON.stringify(user));
    sessionStorage.setItem('autohub_page', page);
    api.mockImplementation(() => new Promise(() => {}));

    render(<App />);

    expect(screen.getByRole('button', { name: label })).toHaveClass('active');
  });

  it.each([
    { role: 'dealer', user: { role: 'DEALER' }, page: 'sell' },
    { role: 'dealer', user: { role: 'DEALER' }, page: 'wishlist' },
    { role: 'admin', user: { role: 'ADMIN' }, page: 'sell' },
    { role: 'admin', user: { role: 'ADMIN' }, page: 'wishlist' }
  ])('does not restore the $role to the $page page', ({ user, page }) => {
    localStorage.setItem('autohub_user', JSON.stringify(user));
    sessionStorage.setItem('autohub_page', page);
    api.mockImplementation(() => new Promise(() => {}));

    render(<App />);

    expect(screen.getByRole('button', { name: 'Browse' })).toHaveClass('active');
    expect(screen.queryByRole('button', { name: 'Sell your car' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Wishlist' })).not.toBeInTheDocument();
  });

  it('does not expose a contact us page', async () => {
    api.mockImplementation(path => path === '/catalog'
      ? Promise.resolve({})
      : Promise.resolve({items:[],total:0}));
    render(<App />);
    await waitFor(() => expect(api).toHaveBeenCalled());
    expect(screen.queryByRole('button', { name: 'Contact' })).not.toBeInTheDocument();
  });

  it('shows role navigation for an admin', async () => {
    localStorage.setItem('autohub_user', JSON.stringify({role:'ADMIN',fullName:'Admin'}));
    api.mockImplementation(path => path === '/admin/stats'
      ? Promise.resolve({dealerships:5,customers:15,availableCars:45,soldRevenue:12470000})
      : Promise.resolve([]));
    render(<App />);
    expect(screen.queryByRole('button', { name: 'Sell your car' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Wishlist' })).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Admin dashboard' }));
    await waitFor(() => expect(screen.getByRole('heading', { name: 'Admin dashboard' })).toBeInTheDocument());
  });

  it('hides customer-only navigation for a dealer', async () => {
    localStorage.setItem('autohub_user', JSON.stringify({role:'DEALER',fullName:'Dealer'}));
    api.mockResolvedValue([]);
    render(<App />);
    expect(screen.queryByRole('button', { name: 'Sell your car' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Wishlist' })).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Dealer dashboard' })).toBeInTheDocument();
  });

  it('reflects wishlist changes and replaces enquire for an active enquiry', async () => {
    localStorage.setItem('autohub_user', JSON.stringify({id:3,role:'CUSTOMER',fullName:'Customer'}));
    api.mockImplementation(path => {
      if (path === '/catalog') return Promise.resolve({});
      if (path.startsWith('/cars?')) return Promise.resolve({items:[{
        configuration_id:7,make_name:'Honda',model_name:'Amaze',year:2020,fuel:'PETROL',
        transmission:'AUTOMATIC',color:'Silver',car_count:1,dealership_count:1,min_price:660000
      }],total:1});
      if (path.startsWith('/configurations/7/cars?')) return Promise.resolve([{
        id:12,price:660000,mileage:41000,city:'New Delhi',dealership_name:'Capital Drive',
        in_wishlist:false,has_active_enquiry:true
      }]);
      if (path === '/wishlist/12') return Promise.resolve({inWishlist:true});
      return Promise.resolve([]);
    });

    await act(async () => {
      render(<App />);
      await Promise.resolve();
      await Promise.resolve();
    });
    fireEvent.click(await screen.findByRole('button', {name:'View cars'}));
    const wishlistButton = await screen.findByRole('button', {name:'♡ Wishlist'});
    expect(screen.queryByRole('button', {name:'Enquire'})).not.toBeInTheDocument();
    expect(screen.getByText('Active enquiry')).toBeInTheDocument();

    fireEvent.click(wishlistButton);
    expect(await screen.findByRole('button', {name:'♥ Wishlisted'})).toHaveAttribute('aria-pressed','true');
  });

  it('confirms before reserving an eligible car', async () => {
    api.mockResolvedValue([{id:1,status:'ACCEPTED',eligibility_status:'ACTIVE',make_name:'Hyundai',model_name:'Creta',year:2023}]);
    render(<NotificationProvider><CustomerPage user={{role:'CUSTOMER'}} /></NotificationProvider>);
    await screen.findByRole('button', { name: 'Reserve' });
    fireEvent.click(screen.getByRole('button', { name: 'Reserve' }));
    expect(await screen.findByRole('dialog')).toHaveTextContent('Reserve this car for 72 hours?');
    fireEvent.click(screen.getByRole('button', { name: 'Cancel' }));
    expect(api).not.toHaveBeenCalledWith('/enquiries/1/reserve', expect.anything());
    fireEvent.click(screen.getByRole('button', { name: 'Reserve' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Continue' }));
    await waitFor(() => expect(api).toHaveBeenCalledWith('/enquiries/1/reserve', {method:'POST'}));
    expect(await screen.findByRole('status')).toHaveTextContent('Your change has been saved.');
  });

  it('marks an active reservation sale for the reservation holder', async () => {
    api.mockImplementation(path => {
      if (path === '/catalog') return Promise.resolve({});
      if (path === '/dealer/reservations') return Promise.resolve([{
        id:9,
        car_id:12,
        customer_id:31,
        status:'ACTIVE',
        full_name:'Kabir Singh',
        make_name:'Hyundai',
        model_name:'Creta',
        year:2023,
        color:'White'
      }]);
      return Promise.resolve([]);
    });

    render(<NotificationProvider><DealerPage user={{role:'DEALER'}} /></NotificationProvider>);
    fireEvent.click(await screen.findByRole('button', { name:'Reservations' }));
    fireEvent.click(await screen.findByRole('button', { name:'Mark sold' }));

    expect(await screen.findByRole('dialog')).toHaveTextContent('Record reserved vehicle sale');
    fireEvent.change(screen.getByLabelText('Sold price (₹)'), { target:{value:'980000'} });
    fireEvent.click(screen.getByRole('button', { name:'Mark as sold' }));

    await waitFor(() => expect(api).toHaveBeenCalledWith('/dealer/cars/12/sell', {
      method:'POST',
      body:JSON.stringify({soldPrice:980000,buyerCustomerId:31})
    }));
    expect(await screen.findByRole('status')).toHaveTextContent('The vehicle has been marked as sold to the reservation holder.');
  });

  it('shows revoke only for active reservation eligibility', async () => {
    api.mockImplementation(path => {
      if (path === '/catalog') return Promise.resolve({});
      if (path === '/dealer/enquiries') return Promise.resolve([
        {id:1,status:'ACCEPTED',eligibility_status:'ACTIVE',full_name:'Active customer'},
        {id:2,status:'ACCEPTED',eligibility_status:'NONE',full_name:'Other customer'}
      ]);
      return Promise.resolve([]);
    });
    render(<DealerPage user={{role:'DEALER'}} />);

    expect(await screen.findAllByRole('button', { name: 'Revoke' })).toHaveLength(1);
    expect(screen.getAllByRole('button', { name: 'Approve eligibility' })).toHaveLength(1);
    expect(api).not.toHaveBeenCalledWith('/enquiries/1/grant-eligibility', expect.anything());
    expect(api).not.toHaveBeenCalledWith('/enquiries/2/revoke-eligibility', expect.anything());
  });

  it('shows a dealer profile overview with a separate password tab', async () => {
    localStorage.setItem('autohub_user', JSON.stringify({role:'DEALER',fullName:'Rajesh Khanna',email:'dealer1@apexmotors.in'}));
    api.mockImplementation(path => {
      if(path === '/account/profile') return Promise.resolve({
        fullName:'Rajesh Khanna',email:'dealer1@apexmotors.in',phone:'9815001011',role:'DEALER',
        dealership:{id:1,name:'Apex Motors',city:'Chandigarh',state:'Punjab',phone:'9815001001',email:'contact@apexmotors.in',status:'ACTIVE'}
      });
      if(path === '/catalog') return Promise.resolve({});
      if(path.startsWith('/cars?')) return Promise.resolve({items:[],total:0});
      return Promise.resolve([]);
    });
    render(<App />);
    fireEvent.click(screen.getByRole('button', { name: 'Account' }));
    await screen.findByRole('heading', { name: 'Apex Motors' });
    expect(screen.getByText('9815001001')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Change password' }));
    expect(await screen.findByLabelText('Current password')).toBeInTheDocument();
  });

  it('paginates browse results and displays filter errors', async () => {
    api.mockImplementation(path => {
      if (path === '/catalog') return Promise.resolve({
        makes: [{ id: 1, name: 'Maruti Suzuki' }, { id: 2, name: 'Hyundai' }],
        models: [
          { id: 1, name: 'Swift', make_id: 1 },
          { id: 5, name: 'Creta', make_id: 2 }
        ]
      });
      if (path.includes('minPrice=2000')) return Promise.reject(new Error('Minimum price cannot exceed maximum price'));
      if (path.includes('page=2')) return Promise.resolve({
        items: [{ configuration_id: 13, make_name: 'Hyundai', model_name: 'Creta', year: 2023, fuel: 'PETROL', transmission: 'AUTOMATIC', color: 'White', car_count: 1, dealership_count: 1, min_price: 1400000 }],
        total: 15
      });
      return Promise.resolve({
        items: [{ configuration_id: 1, make_name: 'Maruti Suzuki', model_name: 'Swift', year: 2022, fuel: 'PETROL', transmission: 'MANUAL', color: 'Red', car_count: 2, dealership_count: 1, min_price: 600000 }],
        total: 15
      });
    });

    render(<App />);
    expect(await screen.findByText('Page 1 of 2')).toBeInTheDocument();
    expect(screen.getByText('1 dealership')).toBeInTheDocument();

    fireEvent.change(screen.getByLabelText('Make'), { target: { value: '1' } });
    const modelOptions = Array.from(screen.getByLabelText('Model').querySelectorAll('option')).map(o => o.textContent);
    expect(modelOptions).toEqual(['All models', 'Swift']);

    fireEvent.click(screen.getByRole('button', { name: 'Next' }));
    expect(await screen.findByText('Page 2 of 2')).toBeInTheDocument();
    expect(await screen.findByText('Creta')).toBeInTheDocument();

    fireEvent.change(screen.getByPlaceholderText('Min price'), { target: { value: '2000' } });
    expect(await screen.findByText('Minimum price cannot exceed maximum price')).toBeInTheDocument();
  });

  it('shows customer reservation dealership details and accurate counts', async () => {
    api.mockImplementation(path => {
      if (path === '/my/enquiries') return Promise.resolve([
        { id: 1, status: 'ACCEPTED', eligibility_status: 'ACTIVE', make_name: 'Tata', model_name: 'Nexon', year: 2024, dealership_name: 'Capital Drive', dealership_phone: '9811004004', dealership_email: 'info@capitaldrive.in' }
      ]);
      if (path === '/my/reservations') return Promise.resolve([
        { id: 3, status: 'ACTIVE', make_name: 'Tata', model_name: 'Nexon', year: 2024, dealership_name: 'Capital Drive', dealership_phone: '9811004004', dealership_email: 'info@capitaldrive.in', expires_at: '2026-12-19 10:00:00' }
      ]);
      return Promise.resolve([]);
    });

    render(<NotificationProvider><CustomerPage user={{ role: 'CUSTOMER' }} /></NotificationProvider>);
    await screen.findByText('Capital Drive');
    const metricValues = screen.getAllByRole('article').map(card => card.textContent);
    expect(metricValues[0]).toContain('1');
    expect(metricValues[1]).toContain('0');

    fireEvent.click(screen.getByRole('button', { name: 'Reservations' }));
    expect(await screen.findByText('Capital Drive')).toBeInTheDocument();
    expect(screen.queryByText('Awaiting an update')).not.toBeInTheDocument();
  });

  it('lets customer view offers, accept one at a time, and cancel acceptance', async () => {
    let accepted = false;
    api.mockImplementation((path, options) => {
      if (path === '/catalog') return Promise.resolve({});
      if (path === '/sell-requests') return Promise.resolve([
        { id: 10, make_name: 'Hyundai', model_name: 'Creta', reg_number: 'PB10AB1234', asking_price: 1180000, status: 'OPEN', offer_count: 2, pending_offer_count: accepted ? 1 : 2, has_accepted_offer: accepted ? 1 : 0 },
        { id: 11, make_name: 'Maruti Suzuki', model_name: 'Swift', reg_number: 'PB10CD5678', asking_price: 520000, status: 'OPEN', offer_count: 0, pending_offer_count: 0, has_accepted_offer: 0 }
      ]);
      if (path === '/sell-requests/11/offers') return Promise.resolve([]);
      if (path === '/sell-requests/10/offers') return Promise.resolve([
        { id: 101, dealership_name: 'Apex Motors', dealership_city: 'Chandigarh', amount: 1130000, listing_price: 1240000, status: accepted ? 'ACCEPTED' : 'PENDING', request_status: 'OPEN', dealership_phone: accepted ? '9815001001' : null, dealership_email: accepted ? 'contact@apexmotors.in' : null },
        { id: 102, dealership_name: 'Metro Wheels', dealership_city: 'Mohali', amount: 1150000, listing_price: 1255000, status: 'PENDING', request_status: 'OPEN' }
      ]);
      if (path === '/offers/101/accept' && options?.method === 'POST') {
        accepted = true;
        return Promise.resolve({ ok: true });
      }
      if (path === '/offers/101/cancel-acceptance' && options?.method === 'POST') {
        accepted = false;
        return Promise.resolve({ ok: true });
      }
      return Promise.resolve([]);
    });

    render(<NotificationProvider><CustomerPage user={{ role: 'CUSTOMER' }} /></NotificationProvider>);
    fireEvent.click(screen.getByRole('button', { name: 'Sell your car' }));

    fireEvent.click(await screen.findByRole('button', { name: 'View offers (0)' }));
    expect(await screen.findByText('No dealership offers have been submitted for this request yet.')).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: 'View offers (2)' }));
    expect(await screen.findAllByRole('button', { name: 'Accept offer' })).toHaveLength(2);

    fireEvent.click(screen.getAllByRole('button', { name: 'Accept offer' })[0]);
    fireEvent.click(await screen.findByRole('button', { name: 'Continue' }));

    await waitFor(() => expect(api).toHaveBeenCalledWith('/offers/101/accept', { method: 'POST' }));
    expect(await screen.findByText('Another offer awaiting confirmation')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Cancel acceptance' })).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: 'Cancel acceptance' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Continue' }));
    await waitFor(() => expect(api).toHaveBeenCalledWith('/offers/101/cancel-acceptance', { method: 'POST' }));
  });

  it('notifies dealer of accepted offers and supports submitting and confirming offers', async () => {
    api.mockImplementation((path, options) => {
      if (path === '/catalog') return Promise.resolve({});
      if (path === '/sell-requests') return Promise.resolve([
        { id: 1, make_name: 'Hyundai', model_name: 'Creta', year: 2021, mileage: 34000, fuel: 'PETROL', transmission: 'AUTOMATIC', color: 'White', reg_number: 'CH01SR2001', asking_price: 1180000, status: 'OPEN', my_offer_id: null }
      ]);
      if (path === '/dealer/offers') return Promise.resolve([
        { id: 201, request_id: 2, make_name: 'Maruti Suzuki', model_name: 'Swift', year: 2020, mileage: 41000, fuel: 'PETROL', transmission: 'MANUAL', color: 'Blue', reg_number: 'PB10SR2002', amount: 495000, listing_price: 560000, status: 'ACCEPTED', request_status: 'OPEN', customer_name: 'Meera Nair', customer_phone: '9876543204', customer_email: 'meera.nair@example.com' }
      ]);
      if (path === '/sell-requests/1/offers' && options?.method === 'POST') return Promise.resolve({ offerId: 202 });
      if (path === '/offers/201/confirm' && options?.method === 'POST') return Promise.resolve({ carId: 59 });
      return Promise.resolve([]);
    });

    render(<NotificationProvider><DealerPage user={{ role: 'DEALER' }} /></NotificationProvider>);
    expect(await screen.findByText('Sale confirmation needed')).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: 'Open sell requests' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Make offer' }));
    fireEvent.change(screen.getByLabelText('Offer amount (₹)'), { target: { value: '1120000' } });
    fireEvent.change(screen.getByLabelText('Proposed listing price (₹)'), { target: { value: '1230000' } });
    fireEvent.click(screen.getByRole('button', { name: 'Submit offer' }));
    await waitFor(() => expect(api).toHaveBeenCalledWith('/sell-requests/1/offers', {
      method: 'POST',
      body: JSON.stringify({ amount: 1120000, listingPrice: 1230000, message: '' })
    }));

    fireEvent.click(screen.getByRole('button', { name: 'Review offers' }));
    expect(await screen.findByText('Needs your confirmation')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Confirm sale' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Continue' }));
    await waitFor(() => expect(api).toHaveBeenCalledWith('/offers/201/confirm', { method: 'POST' }));
  });
});
