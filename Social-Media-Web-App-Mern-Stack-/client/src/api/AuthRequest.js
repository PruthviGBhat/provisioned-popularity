import axios from 'axios';

const API = axios.create({ baseURL: 'https://dhc69gus6jcrf.cloudfront.net' });
export const logIn = (formData) => API.post('/auth/login', formData); 

export const signUp = (formData) => API.post('/auth/register', formData);